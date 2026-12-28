import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/deals.dart';
import '../data/models.dart';
import '../data/talk_controller.dart';
import '../demo/demo_tools.dart';
import '../l10n/made/texts.dart';
import '../parts/deal_start.dart';
import '../parts/deal_text.dart';
import '../parts/look.dart';
import '../parts/own_direction.dart';
import '../parts/problems.dart';
import '../parts/small.dart';
import '../parts/status_rows.dart';
import '../parts/talk_lines.dart';
import 'order_page.dart';
import 'pay_page.dart';
import '../parts/tag.dart';
import '../parts/format.dart';

/// One talk about one item, with its offers and its order inside.
class TalkPage extends StatefulWidget {
  const TalkPage({super.key, required this.deals, required this.talkId});

  final Deals deals;
  final String talkId;

  @override
  State<TalkPage> createState() => _TalkPageState();
}

class _TalkPageState extends State<TalkPage> with WidgetsBindingObserver {
  late final TalkController _talk;
  final TextEditingController _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _talk = TalkController(
      deals: widget.deals,
      talkId: widget.talkId,
      isRead: _isRead,
    );
    unawaited(_talk.reload());
  }

  bool _isRead() {
    if (!mounted) {
      return false;
    }
    final state = WidgetsBinding.instance.lifecycleState;
    final inFront = state == null || state == AppLifecycleState.resumed;
    return inFront && (ModalRoute.of(context)?.isCurrent ?? true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _talk.see();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _talk.dispose();
    _text.dispose();
    super.dispose();
  }

  void _say() {
    final body = _text.text.trim();
    if (body.isEmpty) {
      return;
    }
    _text.clear();
    widget.deals.outbox.say(widget.talkId, body);
  }

  Future<void> _openOrder(String id) async {
    await openPage<void>(context, OrderPage(deals: widget.deals, orderId: id));
    // Something may have come while the order was on top of the talk.
    if (mounted) {
      _talk.see();
    }
  }

  Future<void> _payOrder(Order order) async {
    await openPage<void>(context, PayPage(deals: widget.deals, order: order));
    if (mounted) {
      unawaited(_talk.reload());
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    return ListenableBuilder(
      listenable: _talk,
      builder: (BuildContext context, Widget? child) {
        final talk = _talk.talk;
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(
            title: talk == null
                ? Text(texts.navTalks)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        talk.item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        texts.talkWith(nameOf(talk.other, texts)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
          ),
          body: SafeArea(
            child: talk == null
                ? Container(
                    alignment: AlignmentDirectional.topStart,
                    padding: const EdgeInsetsDirectional.all(16),
                    child: _talk.problem == null
                        ? Text(texts.loading, style: theme.textTheme.bodyMedium)
                        : RetryRow(
                            message: problemText(_talk.problem!, texts),
                            onRetry: () => unawaited(_talk.reload()),
                          ),
                  )
                : _buildTalk(context, talk),
          ),
        );
      },
    );
  }

  Widget _buildTalk(BuildContext context, Talk talk) {
    final ink = Look.of(context).ink;
    final texts = Texts.of(context);
    final price = talk.item.price;
    final canBegin =
        talk.side == DealSide.buying &&
        talk.item.state == ItemState.live &&
        price != null &&
        talk.offer == null;
    final orderId = talk.orderId;
    final currency = widget.deals.shop.rules.currency;
    // On a small screen with big letters the lower part must leave room to read.
    final most = MediaQuery.sizeOf(context).height * 0.45;

    return Column(
      children: <Widget>[
        DemoTools(
          other: talk.other,
          samePage: () => TalkPage(deals: widget.deals, talkId: talk.id),
        ),
        if (price != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Tag(
                text: money(talk.offer?.amount ?? price, currency),
                oldPrice: talk.offer == null || talk.offer?.amount == price
                    ? null
                    : money(price, currency),
              ),
            ),
          ),
        Expanded(
          child: TalkLines(
            deals: widget.deals,
            controller: _talk,
            onOrder: (String id) => unawaited(_openOrder(id)),
          ),
        ),
        Container(
          constraints: BoxConstraints(maxHeight: most),
          decoration: BoxDecoration(
            color: ink.card,
            border: Border(top: BorderSide(color: ink.line)),
          ),
          child: SingleChildScrollView(
            reverse: true,
            padding: const EdgeInsetsDirectional.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (orderId != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton(
                      onPressed: () => unawaited(_openOrder(orderId)),
                      child: Text(texts.talkSeeOrder),
                    ),
                  ),
                if (canBegin)
                  DealStart(
                    deals: widget.deals,
                    itemId: talk.item.id,
                    price: price,
                    onOrder: (Order order) => unawaited(_payOrder(order)),
                    onOffer: () => unawaited(_talk.reload()),
                    onChanged: () => unawaited(_talk.reload()),
                  ),
                if (orderId != null || canBegin) const SizedBox(height: 12),
                if (talk.other.name.trim().isEmpty)
                  Text(
                    texts.talkClosed(texts.formerMember),
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: ink.ink2),
                  )
                else
                  _buildComposer(texts),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildComposer(Texts texts) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Expanded(
          child: OwnDirection(
            controller: _text,
            builder: (direction, align) => TextField(
              controller: _text,
              textDirection: direction,
              textAlign: align,
              minLines: 1,
              maxLines: 4,
              maxLength: widget.deals.shop.rules.messageMax,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: texts.talkSay,
                counterText: '',
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(
          onPressed: _say,
          tooltip: texts.talkSend,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          color: Theme.of(context).colorScheme.onPrimary,
          icon: const Icon(Icons.send, size: 20),
        ),
      ],
    );
  }
}
