import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../data/photo_picker.dart';
import '../data/search_controller.dart';
import '../data/shop.dart';
import '../l10n/made/texts.dart';
import '../parts/choice_box.dart';
import '../parts/item_grid.dart';
import '../parts/look.dart';
import '../parts/problems.dart';
import '../parts/tokens.dart';
import 'item_page.dart';
import 'search_page.dart';

class LookAroundPage extends StatefulWidget {
  const LookAroundPage({
    super.key,
    required this.shop,
    required this.photoPicker,
    this.top,
  });

  final Shop shop;
  final PhotoPicker photoPicker;

  /// Stands next to the name of the app.
  final Widget? top;

  @override
  State<LookAroundPage> createState() => _LookAroundPageState();
}

class _LookAroundPageState extends State<LookAroundPage> {
  late final SearchState _state;
  final ScrollController _scroll = ScrollController();
  int _lastRevision = 0;

  @override
  void initState() {
    super.initState();
    _state = SearchState(shop: widget.shop, useHomeCache: true);
    _lastRevision = widget.shop.itemsRevision;
    widget.shop.addListener(_onShopChanged);
    _scroll.addListener(_onScroll);
    unawaited(_state.run(const SearchQuery()));
  }

  void _onShopChanged() {
    if (widget.shop.itemsRevision != _lastRevision) {
      _lastRevision = widget.shop.itemsRevision;
      unawaited(_state.retry());
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) {
      return;
    }
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 300) {
      unawaited(_state.loadMore(fromScroll: true));
    }
  }

  @override
  void dispose() {
    widget.shop.removeListener(_onShopChanged);
    _scroll.dispose();
    _state.dispose();
    super.dispose();
  }

  void _openSearch() {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) =>
              SearchPage(shop: widget.shop, photoPicker: widget.photoPicker),
        ),
      ),
    );
  }

  void _openItem(ItemCard card) {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => ItemPage(
            itemId: card.id,
            shop: widget.shop,
            photoPicker: widget.photoPicker,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final locale = Localizations.localeOf(context);

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[_state, widget.shop]),
      builder: (BuildContext context, Widget? child) {
        final items = _state.items;
        final categories = widget.shop.categories
            .where((Category c) => c.parent == null || c.parent!.isEmpty)
            .toList();
        final selectedCategory = _state.query.category;

        return RefreshIndicator(
          onRefresh: () => _state.retry(),
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              SliverPadding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 8),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // With large letters both do not fit into one line.
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Text(
                            texts.appTitle,
                            style: theme.textTheme.labelMedium,
                          ),
                          ?widget.top,
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        texts.startHeadline,
                        style: theme.textTheme.headlineMedium,
                      ),
                      if (_state.offlineSince != null) ...<Widget>[
                        const SizedBox(height: 12),
                        OfflineBar(
                          savedAt: _state.offlineSince!,
                          onRetry: () => unawaited(_state.retry()),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Semantics(
                        button: true,
                        child: InkWell(
                          onTap: _openSearch,
                          borderRadius: BorderRadius.circular(Sizes.radius),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: ink.card,
                              border: Border.all(color: ink.line),
                              borderRadius: BorderRadius.circular(Sizes.radius),
                            ),
                            child: Row(
                              children: <Widget>[
                                Icon(Icons.search, color: ink.ink2),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    texts.searchHint,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: ink.ink2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (categories.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 12),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: <Widget>[
                              TextTab(
                                label: texts.allCategories,
                                selected: selectedCategory == null,
                                onTap: () => unawaited(
                                  _state.run(
                                    _state.query.copyWith(clearCategory: true),
                                  ),
                                ),
                              ),
                              for (final cat in categories)
                                TextTab(
                                  label: cat.names.forLocale(locale),
                                  selected: selectedCategory == cat.slug,
                                  onTap: () => unawaited(
                                    _state.run(
                                      _state.query.copyWith(category: cat.slug),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (_state.error != null &&
                          _state.offlineSince == null &&
                          items.isEmpty)
                        RetryRow(
                          message: problemText(_state.error!, texts),
                          onRetry: () => unawaited(_state.retry()),
                        )
                      else if (_state.loading && items.isEmpty)
                        Padding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            vertical: 24,
                          ),
                          child: Text(
                            texts.loading,
                            style: theme.textTheme.bodyMedium,
                          ),
                        )
                      else if (items.isEmpty && _state.hasSearched)
                        Padding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            vertical: 24,
                          ),
                          child: Text(
                            texts.noItemsYet,
                            style: theme.textTheme.bodyMedium,
                          ),
                        )
                      else if (items.isNotEmpty) ...<Widget>[
                        HeroItemCard(
                          item: items.first,
                          shop: widget.shop,
                          onTap: () => _openItem(items.first),
                        ),
                        if (items.length > 1) ...<Widget>[
                          const SizedBox(height: 20),
                          ItemGrid(
                            items: items.sublist(1),
                            shop: widget.shop,
                            onOpen: _openItem,
                          ),
                        ],
                      ],
                      if (_state.loadingMore) ...<Widget>[
                        const SizedBox(height: 16),
                        Center(
                          child: Text(
                            texts.loading,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                      if (_state.loadMoreError != null) ...<Widget>[
                        const SizedBox(height: 16),
                        RetryRow(
                          message: problemText(_state.loadMoreError!, texts),
                          onRetry: () => unawaited(_state.loadMore()),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
