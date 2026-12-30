import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/choices.dart';
import '../data/deals.dart';
import '../data/models.dart';
import '../data/photo_picker.dart';
import '../data/session.dart';
import '../data/shop.dart';
import '../data/trusts.dart';
import '../l10n/made/texts.dart';
import '../parts/choice_box.dart';
import '../parts/close_account.dart';
import '../parts/deal_links.dart';
import '../parts/item_grid.dart';
import '../parts/look.dart';
import '../parts/my_item_row.dart';
import '../parts/problems.dart';
import '../parts/settings_section.dart';
import '../parts/tokens.dart';
import 'item_page.dart';
import 'sign_in_page.dart';

class MinePage extends StatefulWidget {
  const MinePage({
    super.key,
    required this.deals,
    required this.shop,
    required this.session,
    required this.choices,
    required this.photoPicker,
  });

  final Deals deals;
  final Shop shop;
  final Session session;
  final Choices choices;
  final PhotoPicker photoPicker;

  @override
  State<MinePage> createState() => _MinePageState();
}

class _MinePageState extends State<MinePage> {
  static const List<ItemState> _tabs = <ItemState>[
    ItemState.live,
    ItemState.draft,
    ItemState.reserved,
    ItemState.sold,
  ];

  ItemState _selected = ItemState.live;
  List<Item> _items = const <Item>[];
  bool _loading = false;

  /// Without this, "0 things" would only mean that nobody has looked yet.
  bool _known = false;
  ApiProblem? _error;
  int _requestId = 0;
  int _lastRevision = 0;
  String? _lastMemberId;

  @override
  void initState() {
    super.initState();
    _lastRevision = widget.shop.itemsRevision;
    _lastMemberId = widget.session.member?.id;
    widget.session.addListener(_onStateChanged);
    widget.shop.addListener(_onStateChanged);
    if (widget.session.isSignedIn) {
      unawaited(_loadItems());
    }
  }

  void _onStateChanged() {
    final memberId = widget.session.member?.id;
    final rev = widget.shop.itemsRevision;
    if (memberId != _lastMemberId) {
      _lastMemberId = memberId;
      _lastRevision = rev;
      if (memberId == null) {
        _requestId++;
        setState(() {
          _items = const <Item>[];
          _known = false;
          _loading = false;
          _error = null;
        });
      } else {
        // The things of the person before must not stand here.
        _items = const <Item>[];
        _known = false;
        unawaited(_loadItems());
      }
      return;
    }
    if (rev != _lastRevision && memberId != null) {
      _lastRevision = rev;
      unawaited(_loadItems());
    }
  }

  Future<void> _loadItems() async {
    final expectedMemberId = widget.session.member?.id;
    if (expectedMemberId == null) {
      return;
    }
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final loaded = <Item>[];
      String? cursor;
      do {
        final page = await widget.shop.getMyItems(cursor: cursor);
        if (!mounted ||
            id != _requestId ||
            widget.session.member?.id != expectedMemberId) {
          return;
        }
        loaded.addAll(page.items);
        cursor = page.next;
      } while (cursor != null && cursor.isNotEmpty && loaded.length < 200);
      setState(() {
        _items = loaded;
        _known = true;
        _loading = false;
      });
    } on ApiProblem catch (problem) {
      if (!mounted ||
          id != _requestId ||
          widget.session.member?.id != expectedMemberId) {
        return;
      }
      setState(() {
        _error = problem;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_onStateChanged);
    widget.shop.removeListener(_onStateChanged);
    super.dispose();
  }

  void _openSignIn({bool join = false}) {
    unawaited(
      Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (BuildContext context) => SignInPage(
            session: widget.session,
            shop: widget.shop,
            initialJoin: join,
          ),
        ),
      ),
    );
  }

  void _openItem(Item item) {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => ItemPage(
            itemId: item.id,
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
      listenable: Listenable.merge(<Listenable>[
        widget.session,
        widget.choices,
        widget.shop,
      ]),
      builder: (BuildContext context, Widget? child) {
        final member = widget.session.member;
        // Only the staff hides a thing. Most people never need this tab.
        final tabs = <ItemState>[
          ..._tabs,
          if (_count(ItemState.hidden) > 0) ItemState.hidden,
        ];
        final selected = tabs.contains(_selected) ? _selected : ItemState.live;
        final filtered = _items.where((Item i) => i.state == selected).toList();

        return RefreshIndicator(
          onRefresh: _loadItems,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsetsDirectional.all(16),
            children: <Widget>[
              Text(texts.navMine, style: theme.textTheme.headlineMedium),
              const SizedBox(height: 12),
              if (member == null)
                Container(
                  padding: const EdgeInsetsDirectional.all(16),
                  decoration: BoxDecoration(
                    color: ink.card,
                    border: Border.all(color: ink.line),
                    borderRadius: BorderRadius.circular(Sizes.radius),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        texts.signInPromptMine,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          FilledButton(
                            onPressed: () => _openSignIn(),
                            child: Text(texts.signIn),
                          ),
                          OutlinedButton(
                            onPressed: () => _openSignIn(join: true),
                            child: Text(texts.join),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              else ...<Widget>[
                Text(member.name, style: theme.textTheme.titleLarge),
                if (member.town.isNotEmpty)
                  Text(member.town, style: theme.textTheme.bodySmall),
                const SizedBox(height: 16),
                DealLinks(deals: widget.deals, photoPicker: widget.photoPicker),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      texts.myItemsHeading,
                      style: theme.textTheme.titleLarge,
                    ),
                    if (_known)
                      Text(
                        texts.itemCount(_items.length),
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (final state in tabs)
                        TextTab(
                          label: _known
                              ? '${stateLabel(state, texts)} (${_count(state)})'
                              : stateLabel(state, texts),
                          selected: selected == state,
                          onTap: () => setState(() => _selected = state),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_error != null) ...<Widget>[
                  RetryRow(
                    message: problemText(_error!, texts),
                    onRetry: () => unawaited(_loadItems()),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_error != null && _items.isEmpty)
                  const SizedBox.shrink()
                else if (_loading && _items.isEmpty)
                  Text(texts.loading, style: theme.textTheme.bodyMedium)
                else if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      vertical: 12,
                    ),
                    child: Text(
                      texts.noMyItemsInState,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: ink.ink2,
                      ),
                    ),
                  )
                else
                  for (final item in filtered) ...<Widget>[
                    MyItemRow(
                      item: item,
                      shop: widget.shop,
                      locale: locale,
                      onTap: () => _openItem(item),
                    ),
                    const SizedBox(height: 8),
                  ],
              ],
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 20),
              SettingsSection(session: widget.session, choices: widget.choices),
              if (widget.session.isSignedIn) ...<Widget>[
                const SizedBox(height: 32),
                CloseAccount(
                  trusts: Trusts(widget.shop.api),
                  session: widget.session,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  int _count(ItemState state) =>
      _items.where((Item i) => i.state == state).length;
}
