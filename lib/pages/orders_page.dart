import 'package:flutter/material.dart' hide Ink;

import '../data/deals.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import '../parts/choice_box.dart';
import '../parts/deal_text.dart';
import '../parts/format.dart';
import '../parts/live_list.dart';
import '../parts/look.dart';
import '../parts/small.dart';
import 'order_page.dart';

class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key, required this.deals});

  final Deals deals;

  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  DealSide _side = DealSide.buying;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(texts.orderListTitle)),
      body: SafeArea(
        child: LiveList<Order>(
          key: ValueKey<DealSide>(_side),
          deals: widget.deals,
          load: (String? cursor) => widget.deals.orders(_side, cursor: cursor),
          idOf: (Order order) => order.id,
          empty: texts.orderListEmpty,
          header: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final side in DealSide.values)
                  ChoiceBox(
                    label: side == DealSide.buying
                        ? texts.orderBuying
                        : texts.orderSelling,
                    selected: _side == side,
                    onTap: () => setState(() => _side = side),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          row: _row,
        ),
      ),
    );
  }

  Widget _row(BuildContext context, Order order) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    return Sheet(
      padding: const EdgeInsetsDirectional.all(12),
      onTap: () => openPageLater(
        context,
        OrderPage(deals: widget.deals, orderId: order.id, withTalk: true),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            order.item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: <Widget>[
              Text(
                orderStateText(order.state, texts),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: order.isOver ? ink.ink2 : ink.stamp,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                money(
                  order.buying ? order.total : order.price + order.postage,
                  widget.deals.shop.rules.currency,
                ),
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
          Text(
            texts.orderWith(nameOf(order.other, texts)),
            style: theme.textTheme.bodySmall?.copyWith(color: ink.ink2),
          ),
        ],
      ),
    );
  }
}
