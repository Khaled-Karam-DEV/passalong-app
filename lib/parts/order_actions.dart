import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/deals.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import '../data/photo_picker.dart';
import '../pages/item_page.dart';
import '../pages/pay_page.dart';
import '../pages/put_up_page.dart';
import 'acting.dart';
import 'deal_text.dart';
import 'format.dart';
import 'small.dart';

/// The one thing that is next, and the way out. The server says what is
/// possible.
class OrderActions extends StatefulWidget {
  const OrderActions({
    super.key,
    required this.deals,
    required this.order,
    required this.onOrder,
    required this.onOldView,
  });

  final Deals deals;
  final Order order;
  final void Function(Order order) onOrder;
  final VoidCallback onOldView;

  @override
  State<OrderActions> createState() => _OrderActionsState();
}

class _OrderActionsState extends State<OrderActions> with Acting<OrderActions> {
  final TextEditingController _tracking = TextEditingController();

  @override
  void onOldView() => widget.onOldView();

  @override
  void dispose() {
    _tracking.dispose();
    super.dispose();
  }

  Future<void> _run(
    String what,
    Future<Order> Function(String key) send,
  ) async {
    Order? order;
    final done = await act('$what ${widget.order.id}', (String key) async {
      order = await send(key);
    });
    if (done && mounted && order != null) {
      widget.onOrder(order!);
    }
  }

  Future<void> _right() async {
    final texts = Texts.of(context);
    final sure = await askSure(
      context,
      question: texts.orderRightSure(nameOf(widget.order.seller, texts)),
      yes: texts.sure,
    );
    if (sure && mounted) {
      await _run(
        'right',
        (String key) => widget.deals.orderIsRight(widget.order.id, key),
      );
    }
  }

  /// The same thing under a new owner. The tag keeps its stamps.
  Future<void> _pass() async {
    final shop = widget.deals.shop;
    Item? item;
    final done = await act('pass ${widget.order.id}', (String key) async {
      item = await shop.getItem(
        await widget.deals.passAlong(widget.order.id, key),
      );
    });
    final passed = item;
    if (!done || !mounted || passed == null) {
      return;
    }
    final photoPicker = DevicePhotoPicker();
    if (passed.state == ItemState.draft) {
      final left = await openPage<Item>(
        context,
        PutUpPage(shop: shop, photoPicker: photoPicker, editingItem: passed),
      );
      // Left as a draft, there is nothing to look at yet.
      if (!mounted || left?.state != ItemState.live) {
        return;
      }
    }
    openPageLater(
      context,
      ItemPage(itemId: passed.id, shop: shop, photoPicker: photoPicker),
    );
  }

  Future<void> _cancel() async {
    final texts = Texts.of(context);
    final sure = await askSure(
      context,
      question: texts.orderCancelSure,
      yes: texts.orderCancel,
    );
    if (sure && mounted) {
      await _run(
        'cancel',
        (String key) => widget.deals.cancelOrder(widget.order.id, key),
      );
    }
  }

  Future<void> _pay() async {
    final paid = await openPage<Order>(
      context,
      PayPage(deals: widget.deals, order: widget.order),
    );
    if (!mounted) {
      return;
    }
    if (paid != null) {
      widget.onOrder(paid);
    } else {
      widget.onOldView();
    }
  }

  Future<void> _send() {
    final text = _tracking.text.trim();
    return _run(
      'send $text',
      (String key) => widget.deals.sendOrder(widget.order.id, text, key),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final can = order.can;
    if (!can.any(<String>{'pay', 'send', 'right', 'cancel', 'pass'}.contains)) {
      return const SizedBox.shrink();
    }
    final texts = Texts.of(context);
    final currency = widget.deals.shop.rules.currency;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (can.contains('send') && !order.handedOver) ...<Widget>[
          TextField(
            controller: _tracking,
            scrollPadding: aboveKeyboard,
            maxLength: 200,
            decoration: InputDecoration(
              labelText: texts.orderTracking,
              helperText: texts.orderTrackingHelp,
              helperMaxLines: 3,
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            if (can.contains('pay'))
              FilledButton(
                onPressed: busy ? null : () => unawaited(_pay()),
                child: Text(texts.orderPay(money(order.total, currency))),
              ),
            if (can.contains('send'))
              FilledButton(
                onPressed: busy ? null : () => unawaited(_send()),
                child: Text(
                  order.handedOver ? texts.orderHandedOver : texts.orderSent,
                ),
              ),
            if (can.contains('right'))
              if (order.state == OrderState.problem)
                OutlinedButton(
                  onPressed: busy ? null : () => unawaited(_right()),
                  child: Text(texts.orderRightAfterAll),
                )
              else
                FilledButton(
                  onPressed: busy ? null : () => unawaited(_right()),
                  child: Text(texts.orderRight),
                ),
            if (can.contains('cancel'))
              OutlinedButton(
                onPressed: busy ? null : () => unawaited(_cancel()),
                child: Text(texts.orderCancel),
              ),
            if (can.contains('pass'))
              OutlinedButton(
                onPressed: busy ? null : () => unawaited(_pass()),
                child: Text(texts.orderPass),
              ),
          ],
        ),
        if (can.contains('pass'))
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 4),
            child: Text(
              texts.orderPassHelp,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ProblemLine(problem: problem),
      ],
    );
  }
}
