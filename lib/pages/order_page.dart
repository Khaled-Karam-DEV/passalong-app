import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/deals.dart';
import '../data/live_line.dart';
import '../data/models.dart';
import '../data/photo_picker.dart';
import '../data/trusts.dart';
import '../demo/demo_scope.dart';
import '../demo/demo_tools.dart';
import '../l10n/made/texts.dart';
import '../parts/deal_text.dart';
import '../parts/format.dart';
import '../parts/look.dart';
import '../parts/order_actions.dart';
import '../parts/order_steps.dart';
import '../parts/order_sums.dart';
import '../parts/order_tag.dart';
import '../parts/order_trust.dart';
import '../parts/problems.dart';
import '../parts/small.dart';
import '../parts/status_rows.dart';
import 'talk_page.dart';

/// One order: where it is, whose turn it is, and what can be done now.
class OrderPage extends StatefulWidget {
  const OrderPage({
    super.key,
    required this.deals,
    required this.orderId,
    this.withTalk = false,
    this.photoPicker,
  });

  final Deals deals;
  final String orderId;

  /// Offers a way to the talk. Not needed when the reader comes from there.
  final bool withTalk;

  /// For photos of a problem. Left out, the phone's own is used.
  final PhotoPicker? photoPicker;

  @override
  State<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<OrderPage> {
  late final StreamSubscription<LiveNews> _news;
  late final PhotoPicker _photoPicker =
      widget.photoPicker ?? DevicePhotoPicker();
  Order? _order;
  Trust? _trust;
  ApiProblem? _problem;
  int _turn = 0;
  bool _openingTalk = false;

  /// The sale ended while somebody was looking.
  bool _endedNow = false;

  @override
  void initState() {
    super.initState();
    _news = widget.deals.news.listen((LiveNews news) {
      if (news.kind == 'again' || news.orderId == widget.orderId) {
        unawaited(_load());
      }
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_news.cancel());
    super.dispose();
  }

  Future<void> _load() async {
    final turn = ++_turn;
    try {
      final order = await widget.deals.order(widget.orderId);
      if (mounted && turn == _turn) {
        _show(order);
      }
      final trust = await Trusts(widget.deals.api).ofOrder(widget.orderId);
      if (mounted && turn == _turn) {
        setState(() => _trust = trust);
      }
    } on ApiProblem catch (problem) {
      if (mounted && turn == _turn) {
        setState(() => _problem = problem);
      }
    }
  }

  /// A late answer must not put an older order over a newer one.
  void _show(Order order) {
    final before = _order;
    setState(() {
      _problem = null;
      if (before == null || order.version >= before.version) {
        _endedNow =
            _endedNow ||
            (before != null &&
                before.state != OrderState.done &&
                order.state == OrderState.done);
        _order = order;
      }
    });
  }

  Future<void> _openTalk(Order order) async {
    setState(() => _openingTalk = true);
    try {
      // Only the buyer can begin a talk. The seller finds it in the list.
      final talk = order.buying
          ? await widget.deals.openTalk(order.item.id)
          : await _talkOf(order);
      if (mounted && talk != null) {
        openPageLater(context, TalkPage(deals: widget.deals, talkId: talk.id));
      }
    } on ApiProblem catch (problem) {
      if (mounted) {
        setState(() => _problem = problem);
      }
    } finally {
      if (mounted) {
        setState(() => _openingTalk = false);
      }
    }
  }

  Future<Talk?> _talkOf(Order order) async {
    String? cursor;
    for (var page = 0; page < 5; page++) {
      final list = await widget.deals.talks(cursor: cursor);
      for (final talk in list.rows) {
        if (talk.item.id == order.item.id && talk.buyer.id == order.buyer.id) {
          return talk;
        }
      }
      cursor = list.next;
      if (cursor == null) {
        return null;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final order = _order;
    return Scaffold(
      appBar: AppBar(title: Text(order?.item.title ?? texts.orderTitle)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsetsDirectional.all(16),
            children: <Widget>[
              // One piece, so that the tag is there to scroll to.
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (_problem != null) ...<Widget>[
                    RetryRow(
                      message: problemText(_problem!, texts),
                      onRetry: () => unawaited(_load()),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (order != null)
                    ..._buildOrder(context, order)
                  else if (_problem == null)
                    Text(texts.loading, style: theme.textTheme.bodyMedium),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// "Send it to" is only true until it is sent.
  static String _placeHeading(Order order, Texts texts) {
    if (order.handedOver) {
      return texts.orderHandOverHeading;
    }
    if (order.address == null) {
      return texts.orderParcelHeading;
    }
    if (order.isOver || !order.buying && order.sentAt != null) {
      return texts.orderAddressPast;
    }
    return order.buying ? texts.orderAddressMine : texts.orderAddressHeading;
  }

  List<Widget> _buildOrder(BuildContext context, Order order) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final locale = Localizations.localeOf(context);
    final currency = widget.deals.shop.rules.currency;
    final quiet = theme.textTheme.bodyMedium?.copyWith(color: ink.ink2);
    final otherName = nameOf(order.other, texts);
    final settleBy = order.settleBy;
    final address = order.address;
    final willMeet = order.handedOver && !order.isOver;

    return <Widget>[
      DemoTools(
        other: order.other,
        order: order,
        samePage: () =>
            OrderPage(deals: widget.deals, orderId: order.id, withTalk: true),
        onChanged: () => unawaited(_load()),
      ),
      if (DemoScope.of(context) != null) const SizedBox(height: 16),
      Text(texts.orderWith(otherName), style: quiet),
      const SizedBox(height: 4),
      Semantics(
        liveRegion: true,
        child: Text(
          orderSentence(order, currency, texts, locale),
          style: theme.textTheme.titleLarge,
        ),
      ),
      const SizedBox(height: 16),
      if (order.state != OrderState.cancelled &&
          order.state != OrderState.refunded)
        OrderSteps(done: order.stepsDone, handedOver: order.handedOver),
      if (order.state == OrderState.sent && settleBy != null) ...<Widget>[
        const SizedBox(height: 12),
        Text(texts.orderSettles(formatMoment(settleBy, locale)), style: quiet),
      ],
      if (order.state == OrderState.done)
        OrderTag(deals: widget.deals, order: order, endedNow: _endedNow),
      const SizedBox(height: 16),
      OrderActions(
        deals: widget.deals,
        order: order,
        onOrder: (Order order) {
          _show(order);
          // What can be said about it changes with the order.
          unawaited(_load());
        },
        onOldView: () => unawaited(_load()),
      ),
      if (_trust case final Trust trust)
        OrderTrust(
          deals: widget.deals,
          order: order,
          trust: trust,
          photoPicker: _photoPicker,
          onChanged: () => unawaited(_load()),
        ),
      if (widget.withTalk && order.other.name.trim().isNotEmpty)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: _openingTalk ? null : () => unawaited(_openTalk(order)),
            child: Text(texts.orderTalk(otherName)),
          ),
        ),
      const SizedBox(height: 24),
      Text(texts.orderMoneyHeading, style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      OrderSums(order: order, currency: currency),
      if (address != null || order.tracking.isNotEmpty || willMeet) ...<Widget>[
        const SizedBox(height: 24),
        Text(_placeHeading(order, texts), style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (address != null)
          SelectableText(
            own(
              <String>[
                address.name,
                address.street,
                '${address.postcode} ${address.town}'.trim(),
                address.country,
              ].join('\n'),
            ),
            style: theme.textTheme.bodyLarge,
          ),
        if (willMeet) Text(texts.payHandOver, style: theme.textTheme.bodyLarge),
        if (order.tracking.isNotEmpty)
          Text(texts.orderTrackingIs(order.tracking), style: quiet),
      ],
      const SizedBox(height: 24),
      Text(texts.orderStoryHeading, style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      for (final event in order.events)
        if (orderEventText(event.kind, order, texts) case final String line)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: <Widget>[
                Text(line, style: theme.textTheme.bodyMedium),
                Text(formatMoment(event.at, locale), style: quiet),
              ],
            ),
          ),
    ];
  }
}
