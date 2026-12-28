import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../l10n/made/texts.dart';
import 'format.dart';
import 'look.dart';
import 'small.dart';

/// The money of an order, as the reader's side sees it.
class OrderSums extends StatelessWidget {
  const OrderSums({super.key, required this.order, required this.currency});

  final Order order;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final backAgain =
        order.state == OrderState.cancelled ||
        order.state == OrderState.refunded;
    final lines = <(String, int, bool)>[
      (texts.orderPrice, order.price, false),
      if (!order.handedOver) (texts.orderPostage, order.postage, false),
      if (order.buying) ...<(String, int, bool)>[
        (texts.orderFee, order.fee, false),
        (texts.orderTotal, order.total, true),
      ],
      if (order.refunded > 0) (texts.orderBack, order.refunded, false),
      if (!order.buying)
        (
          texts.orderYouGet,
          backAgain ? 0 : order.price + order.postage - order.refunded,
          true,
        ),
    ];
    return Sheet(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
      child: Column(
        children: <Widget>[
          for (final (index, line) in lines.indexed) ...<Widget>[
            if (index > 0) const Divider(height: 1),
            SumLine(
              label: line.$1,
              amount: money(line.$2, currency),
              strong: line.$3,
            ),
          ],
        ],
      ),
    );
  }
}

class SumLine extends StatelessWidget {
  const SumLine({
    super.key,
    required this.label,
    required this.amount,
    this.strong = false,
  });

  final String label;
  final String amount;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(vertical: 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Look.of(context).ink.ink2,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              amount,
              textDirection: TextDirection.ltr,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
