import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/deals.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import '../pages/pay_page.dart';
import '../pages/order_page.dart';
import '../pages/sign_in_page.dart';
import '../pages/talk_page.dart';
import 'acting.dart';
import 'deal_start.dart';
import 'deal_text.dart';
import 'format.dart';
import 'look.dart';
import 'small.dart';

/// What somebody who is not the seller can do with a live item.
class ItemBuyer extends StatefulWidget {
  const ItemBuyer({
    super.key,
    required this.deals,
    required this.item,
    required this.price,
    required this.onChanged,
  });

  final Deals deals;
  final Item item;
  final int price;
  final VoidCallback onChanged;

  @override
  State<ItemBuyer> createState() => _ItemBuyerState();
}

class _ItemBuyerState extends State<ItemBuyer> with Acting<ItemBuyer> {
  @override
  void onOldView() => widget.onChanged();

  Future<bool> _signedIn() async {
    final session = widget.deals.shop.session;
    if (session.isSignedIn) {
      return true;
    }
    await openPage<bool>(
      context,
      SignInPage(session: session, shop: widget.deals.shop),
    );
    if (!mounted || !session.isSignedIn) {
      return false;
    }
    // It may be their own item.
    widget.onChanged();
    return true;
  }

  Future<void> _openTalk() async {
    if (!await _signedIn() || !mounted) {
      return;
    }
    Talk? talk;
    final done = await act('talk ${widget.item.id}', (_) async {
      talk = await widget.deals.openTalk(widget.item.id);
    });
    if (done && mounted) {
      await openPage<void>(
        context,
        TalkPage(deals: widget.deals, talkId: talk!.id),
      );
      if (mounted) {
        widget.onChanged();
      }
    }
  }

  Future<void> _reserved(Order order) async {
    final navigator = Navigator.of(context);
    final deals = widget.deals;
    await openPage<Order>(context, PayPage(deals: deals, order: order));
    if (mounted) {
      widget.onChanged();
    }
    if (!navigator.mounted) {
      return;
    }
    // The page below may have loaded again, and show this no more.
    unawaited(
      navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) =>
              OrderPage(deals: deals, orderId: order.id, withTalk: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final item = widget.item;
    final rules = widget.deals.shop.rules;
    final fee = feeFor(widget.price, rules);
    final all = money(widget.price + item.postage + fee, rules.currency);
    final forUs = money(fee, rules.currency);
    final quiet = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: Look.of(context).ink.ink2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DealStart(
          deals: widget.deals,
          itemId: item.id,
          price: widget.price,
          mayBegin: _signedIn,
          onOrder: (Order order) => unawaited(_reserved(order)),
          onOffer: _openTalk,
          onChanged: widget.onChanged,
        ),
        const SizedBox(height: 12),
        Text(
          item.postage == 0
              ? texts.buyInAllHand(all, forUs)
              : texts.buyInAll(all, forUs),
          style: quiet,
        ),
        Text(texts.buyHeld, style: quiet),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: busy ? null : () => unawaited(_openTalk()),
            child: Text(texts.buyAsk),
          ),
        ),
        ProblemLine(problem: problem),
      ],
    );
  }
}
