import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../data/photo_picker.dart';
import '../data/search_controller.dart';
import '../data/shop.dart';
import '../l10n/made/texts.dart';
import '../parts/filter_sheet.dart';
import '../parts/item_grid.dart';
import '../parts/look.dart';
import '../parts/problems.dart';
import '../parts/tokens.dart';
import 'item_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.shop,
    required this.photoPicker,
    this.initialQuery = const SearchQuery(),
  });

  final Shop shop;
  final PhotoPicker photoPicker;
  final SearchQuery initialQuery;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final SearchState _state;
  late final TextEditingController _text;
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _state = SearchState(shop: widget.shop, initialQuery: widget.initialQuery);
    _text = TextEditingController(text: widget.initialQuery.q);
    _scroll.addListener(_onScroll);
    if (widget.initialQuery.q.isNotEmpty || widget.initialQuery.hasFilters) {
      unawaited(_state.run(widget.initialQuery));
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
    _scroll.dispose();
    _text.dispose();
    _state.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final updated = await showModalBottomSheet<SearchQuery>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => FilterSheet(
        initial: _state.query,
        categories: widget.shop.categories,
        currency: widget.shop.rules.currency,
      ),
    );
    if (updated != null && mounted) {
      await _state.run(updated);
    }
  }

  void _clearQuery() {
    _text.clear();
    unawaited(_state.run(_state.query.copyWith(q: '')));
  }

  void _clearAll() {
    _text.clear();
    unawaited(_state.run(const SearchQuery()));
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

    return ListenableBuilder(
      listenable: _state,
      builder: (BuildContext context, Widget? child) {
        final filterCount = _state.query.activeFilterCount;
        final items = _state.items;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: TextField(
              controller: _text,
              autofocus: true,
              maxLength: 100,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: texts.searchHint,
                counterText: '',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                fillColor: ink.page,
                filled: true,
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 8,
                  vertical: 12,
                ),
              ),
              onChanged: (String value) {
                _state.debounceSearch(_state.query.copyWith(q: value));
              },
              onSubmitted: (String value) {
                unawaited(_state.run(_state.query.copyWith(q: value)));
              },
            ),
            actions: <Widget>[
              if (_text.text.isNotEmpty)
                IconButton(
                  tooltip: texts.searchClear,
                  icon: const Icon(Icons.close),
                  onPressed: _clearQuery,
                ),
              IconButton(
                tooltip: filterCount > 0
                    ? texts.filtersActive(filterCount)
                    : texts.filters,
                icon: Badge(
                  isLabelVisible: filterCount > 0,
                  backgroundColor: ink.stamp,
                  textColor: Theme.of(context).colorScheme.onPrimary,
                  label: ExcludeSemantics(child: Text('$filterCount')),
                  child: Icon(
                    Icons.tune,
                    color: filterCount > 0 ? ink.stamp : ink.ink,
                  ),
                ),
                onPressed: () => unawaited(_openFilters()),
              ),
            ],
          ),
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: () => _state.retry(),
              child: ListView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsetsDirectional.all(16),
                children: <Widget>[
                  if (_state.similar && items.isNotEmpty) ...<Widget>[
                    Container(
                      padding: const EdgeInsetsDirectional.all(12),
                      decoration: BoxDecoration(
                        color: ink.raised,
                        border: Border.all(color: ink.line),
                        borderRadius: BorderRadius.circular(Sizes.radius),
                      ),
                      child: Text(
                        texts.similarNotice,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_state.error != null && items.isEmpty)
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
                  else if (items.isEmpty && _state.hasSearched) ...<Widget>[
                    Padding(
                      padding: const EdgeInsetsDirectional.symmetric(
                        vertical: 24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            texts.searchEmpty,
                            style: theme.textTheme.titleMedium,
                          ),
                          if (_state.query.q.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 4),
                            Text(
                              texts.searchEmptyTip,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                          if (_state.query.hasFilters) ...<Widget>[
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: _clearAll,
                              child: Text(texts.clearFilters),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ] else if (items.isNotEmpty)
                    ItemGrid(items: items, shop: widget.shop, onOpen: _openItem)
                  else
                    Padding(
                      padding: const EdgeInsetsDirectional.symmetric(
                        vertical: 24,
                      ),
                      child: Text(
                        texts.searchStart,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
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
        );
      },
    );
  }
}
