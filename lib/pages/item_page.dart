import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/models.dart';
import '../data/photo_picker.dart';
import '../data/shop.dart';
import '../l10n/made/texts.dart';
import '../parts/deals_scope.dart';
import '../parts/item_body.dart';
import '../parts/item_buyer.dart';
import '../parts/item_grid.dart';
import '../parts/problems.dart';
import 'put_up_page.dart';
import '../data/trusts.dart';
import 'reason_page.dart';
import 'reviews_page.dart';
import '../parts/small.dart';
import '../parts/save_button.dart';

class ItemPage extends StatefulWidget {
  const ItemPage({
    super.key,
    required this.itemId,
    required this.shop,
    required this.photoPicker,
  });

  final String itemId;
  final Shop shop;
  final PhotoPicker photoPicker;

  @override
  State<ItemPage> createState() => _ItemPageState();
}

class _ItemPageState extends State<ItemPage> {
  Item? _item;
  List<ItemCard> _likeIt = const <ItemCard>[];
  DateTime? _offlineSince;
  ApiProblem? _error;
  bool _gone = false;
  bool _loading = true;
  bool _acting = false;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
      _gone = false;
    });

    DateTime? cachedAt;
    if (_item == null) {
      final cached = await widget.shop.readCachedItem(widget.itemId);
      if (!mounted || id != _requestId) {
        return;
      }
      if (cached != null) {
        cachedAt = cached.savedAt;
        setState(() => _item = cached.item);
      }
    }

    try {
      final fresh = await widget.shop.getItem(widget.itemId);
      if (!mounted || id != _requestId) {
        return;
      }
      final isHidden =
          !fresh.mine &&
          (fresh.state == ItemState.removed || fresh.state == ItemState.hidden);
      setState(() {
        _item = fresh;
        _gone = isHidden;
        _offlineSince = null;
        _error = null;
        _loading = false;
      });
      if (isHidden) {
        unawaited(_loadLikeIt(id));
      }
    } on ApiProblem catch (problem) {
      if (!mounted || id != _requestId) {
        return;
      }
      if (problem.status == 404 || problem.code == 'item_gone') {
        setState(() {
          _item = null;
          _gone = true;
          _loading = false;
        });
        unawaited(_loadLikeIt(id));
        return;
      }
      if (_item != null && problem.isOffline) {
        final cached = cachedAt == null
            ? await widget.shop.readCachedItem(widget.itemId)
            : null;
        if (!mounted || id != _requestId) {
          return;
        }
        setState(() {
          _offlineSince = cachedAt ?? cached?.savedAt;
          _error = problem;
          _loading = false;
        });
        return;
      }
      setState(() {
        _error = problem;
        _loading = false;
      });
    }
  }

  Future<void> _loadLikeIt(int id) async {
    try {
      final cards = await widget.shop.getItemsLikeIt(widget.itemId);
      if (!mounted || id != _requestId) {
        return;
      }
      setState(() => _likeIt = cards.items);
    } on Object {
      // Similar items are optional when the item is gone.
    }
  }

  Future<void> _editItem(
    Item item, {
    Map<String, String>? initialErrors,
  }) async {
    final updated = await Navigator.of(context).push<Item>(
      MaterialPageRoute<Item>(
        builder: (BuildContext context) => PutUpPage(
          shop: widget.shop,
          photoPicker: widget.photoPicker,
          editingItem: item,
          initialFieldErrors: initialErrors,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    if (updated != null) {
      setState(() => _item = updated);
    } else {
      unawaited(_load());
    }
  }

  Future<void> _toggleLive(Item item, {required bool publish}) async {
    if (_acting) {
      return;
    }
    setState(() {
      _acting = true;
      _error = null;
    });
    try {
      final updated = publish
          ? await widget.shop.publishItem(item.id)
          : await widget.shop.unpublishItem(item.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _item = updated;
        _acting = false;
      });
    } on ApiProblem catch (problem) {
      if (!mounted) {
        return;
      }
      setState(() {
        _acting = false;
        _error = problem;
      });
      if (publish && problem.fields.isNotEmpty) {
        await _editItem(item, initialErrors: problem.fields);
      }
    }
  }

  Future<void> _confirmRemove(Item item) async {
    final texts = Texts.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(texts.removeItem),
        content: Text(texts.removeConfirm),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(texts.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(texts.remove),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _acting = true);
    try {
      await widget.shop.removeItem(item.id);
      if (!mounted) {
        return;
      }
      closePage<void>(context);
    } on ApiProblem catch (problem) {
      if (!mounted) {
        return;
      }
      setState(() {
        _acting = false;
        _error = problem;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final item = _item;

    return Scaffold(
      appBar: AppBar(title: Text(item?.title ?? texts.appTitle)),
      body: SafeArea(
        child: _gone
            ? _buildGone(texts, theme)
            : item == null && _loading
            ? Container(
                alignment: AlignmentDirectional.topStart,
                padding: const EdgeInsetsDirectional.all(16),
                child: Text(texts.loading, style: theme.textTheme.bodyMedium),
              )
            : item == null && _error != null
            ? Padding(
                padding: const EdgeInsetsDirectional.all(16),
                child: RetryRow(
                  message: problemText(_error!, texts),
                  onRetry: () => unawaited(_load()),
                ),
              )
            : item == null
            ? const SizedBox.shrink()
            : ItemBody(
                item: item,
                shop: widget.shop,
                buyer: _buyer(item),
                saver: _saver(item),
                onReviews: item.mine || item.seller.name.isEmpty
                    ? null
                    : () => openPageLater(
                        context,
                        ReviewsPage(api: widget.shop.api, person: item.seller),
                      ),
                onReport: item.mine || !widget.shop.session.isSignedIn
                    ? null
                    : () => unawaited(_report(item)),
                acting: _acting,
                offlineSince: _offlineSince,
                error: _error,
                onRefresh: _load,
                onEdit: () => unawaited(_editItem(item)),
                onToggleLive: (bool publish) =>
                    unawaited(_toggleLive(item, publish: publish)),
                onRemove: () => unawaited(_confirmRemove(item)),
              ),
      ),
    );
  }

  Future<void> _report(Item item) async {
    final texts = Texts.of(context);
    final sent = await openPage<bool>(
      context,
      ReasonPage(
        title: texts.reportStart,
        question: texts.reportQuestion,
        reasons: <String, String>{
          'not_allowed': texts.reportNotAllowed,
          'fake': texts.reasonFake,
          'wrong_words': texts.reportWrongWords,
          'rude': texts.reportRude,
          'other': texts.reportOther,
        },
        wordsLabel: texts.reviewWords,
        wordsNeeded: false,
        onSend: (String reason, String words, _) =>
            Trusts(widget.shop.api).report(item.id, reason, words),
      ),
    );
    if (sent == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(texts.reportDone)));
    }
  }

  Widget? _saver(Item item) {
    final saved = item.saved;
    final isSold = item.state == ItemState.sold;
    // Nobody needs to save what is no longer for sale. But whoever did must be
    // able to take it off the list again.
    return saved == null || (isSold && !saved)
        ? null
        : SaveButton(
            shop: widget.shop,
            itemId: item.id,
            saved: saved,
            withNews: !isSold,
          );
  }

  Widget? _buyer(Item item) {
    final price = item.price;
    if (item.mine || item.state != ItemState.live || price == null) {
      return null;
    }
    return ItemBuyer(
      deals: DealsScope.of(context),
      item: item,
      price: price,
      onChanged: () => unawaited(_load()),
    );
  }

  Widget _buildGone(Texts texts, ThemeData theme) {
    return ListView(
      padding: const EdgeInsetsDirectional.all(16),
      children: <Widget>[
        Text(texts.itemGone, style: theme.textTheme.headlineMedium),
        if (_likeIt.isNotEmpty) ...<Widget>[
          const SizedBox(height: 20),
          Text(texts.othersLikeIt, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          ItemGrid(
            items: _likeIt,
            shop: widget.shop,
            onOpen: (ItemCard card) {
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
            },
          ),
        ],
      ],
    );
  }
}
