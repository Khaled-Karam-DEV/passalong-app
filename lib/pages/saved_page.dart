import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/models.dart';
import '../data/photo_picker.dart';
import '../data/shop.dart';
import '../l10n/made/texts.dart';
import '../parts/item_grid.dart';
import '../parts/problems.dart';
import '../parts/small.dart';
import 'item_page.dart';

class SavedPage extends StatefulWidget {
  const SavedPage({super.key, required this.shop, required this.photoPicker});

  final Shop shop;
  final PhotoPicker photoPicker;

  @override
  State<SavedPage> createState() => _SavedPageState();
}

class _SavedPageState extends State<SavedPage> {
  List<ItemCard> _items = const <ItemCard>[];
  String? _next;
  bool _loaded = false;
  bool _loading = false;
  bool _loadingMore = false;
  int _generation = 0;
  ApiProblem? _problem;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool more = false}) async {
    if (more) {
      final cursor = _next;
      if (_loading || _loadingMore || cursor == null || cursor.isEmpty) {
        return;
      }
      final gen = _generation;
      setState(() {
        _loadingMore = true;
        _problem = null;
      });
      try {
        final page = await widget.shop.getSaved(cursor: cursor);
        if (!mounted || gen != _generation) {
          return;
        }
        final seen = _items.map((ItemCard c) => c.id).toSet();
        final next = page.next;
        setState(() {
          _items = <ItemCard>[
            ..._items,
            ...page.items.where((ItemCard c) => seen.add(c.id)),
          ];
          _next = next == null || next.isEmpty ? null : next;
          _loaded = true;
        });
      } on ApiProblem catch (problem) {
        if (mounted && gen == _generation) {
          setState(() => _problem = problem);
        }
      } finally {
        if (mounted && gen == _generation) {
          setState(() => _loadingMore = false);
        }
      }
      return;
    }

    final gen = ++_generation;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _problem = null;
    });
    try {
      final page = await widget.shop.getSaved();
      if (!mounted || gen != _generation) {
        return;
      }
      final seen = <String>{};
      final next = page.next;
      setState(() {
        _items = page.items.where((ItemCard c) => seen.add(c.id)).toList();
        _next = next == null || next.isEmpty ? null : next;
        _loaded = true;
      });
    } on ApiProblem catch (problem) {
      if (mounted && gen == _generation) {
        setState(() => _problem = problem);
      }
    } finally {
      if (mounted && gen == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _open(ItemCard item) async {
    await openPage<void>(
      context,
      ItemPage(
        itemId: item.id,
        shop: widget.shop,
        photoPicker: widget.photoPicker,
      ),
    );
    // It may not be saved any more.
    if (mounted) {
      unawaited(_load());
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final problem = _problem;
    return Scaffold(
      appBar: AppBar(title: Text(texts.savedTitle)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsetsDirectional.all(16),
            children: <Widget>[
              if (problem != null)
                RetryRow(
                  message: problemText(problem, texts),
                  onRetry: () => unawaited(_load()),
                ),
              if (!_loaded && problem == null) Text(texts.loading),
              if (_loaded && _items.isEmpty)
                Text(
                  texts.savedEmpty,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              if (_items.isNotEmpty)
                ItemGrid(
                  items: _items,
                  shop: widget.shop,
                  onOpen: (ItemCard item) => unawaited(_open(item)),
                ),
              if (_next != null && _next!.isNotEmpty)
                TextButton(
                  onPressed: _loading || _loadingMore
                      ? null
                      : () => unawaited(_load(more: true)),
                  child: Text(texts.talksOlder),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
