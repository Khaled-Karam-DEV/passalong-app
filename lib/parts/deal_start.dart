import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/deals.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import 'acting.dart';
import 'format.dart';
import 'price_form.dart';
import 'small.dart';

/// The two ways a deal begins: the full price, or another one.
class DealStart extends StatefulWidget {
  const DealStart({
    super.key,
    required this.deals,
    required this.itemId,
    required this.price,
    required this.onOrder,
    required this.onOffer,
    required this.onChanged,
    this.mayBegin,
  });

  final Deals deals;
  final String itemId;
  final int price;
  final void Function(Order order) onOrder;
  final Future<void> Function() onOffer;
  final VoidCallback onChanged;

  /// Asked before anything begins, for example to sign in first.
  final Future<bool> Function()? mayBegin;

  @override
  State<DealStart> createState() => _DealStartState();
}

class _DealStartState extends State<DealStart> with Acting<DealStart> {
  bool _saying = false;

  @override
  void onOldView() => widget.onChanged();

  Future<bool> _may() async => await widget.mayBegin?.call() ?? true;

  Future<void> _buy() async {
    if (!await _may() || !mounted) {
      return;
    }
    Order? order;
    final done = await act('buy ${widget.itemId}', (String key) async {
      order = await widget.deals.buyNow(widget.itemId, key);
    });
    if (done && mounted && order != null) {
      widget.onOrder(order!);
    }
  }

  Future<void> _offer(int amount) async {
    final done = await act('offer ${widget.itemId} $amount', (
      String key,
    ) async {
      await widget.deals.makeOffer(widget.itemId, amount, key);
      // Where this form closes, "Buy it" comes under the finger. So it stays,
      // and takes no press, until the offer stands somewhere.
      if (mounted) {
        await widget.onOffer();
      }
    });
    if (done && mounted) {
      setState(() => _saying = false);
    }
  }

  Future<void> _say() async {
    if (await _may() && mounted) {
      setState(() => _saying = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final rules = widget.deals.shop.rules;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_saying)
          PriceForm(
            full: widget.price,
            rules: rules,
            busy: busy,
            onPrice: (int amount) => unawaited(_offer(amount)),
            onLeave: () => setState(() {
              _saying = false;
              problem = null;
            }),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton(
                onPressed: busy ? null : () => unawaited(_buy()),
                child: Text(texts.buyBuy(money(widget.price, rules.currency))),
              ),
              OutlinedButton(
                onPressed: busy ? null : () => unawaited(_say()),
                child: Text(texts.buySayPrice),
              ),
            ],
          ),
        ProblemLine(problem: problem),
      ],
    );
  }
}
