import 'package:flutter/material.dart' hide Ink;

import '../data/deals.dart';
import '../data/photo_picker.dart';
import '../l10n/made/texts.dart';
import '../pages/news_page.dart';
import '../pages/orders_page.dart';
import '../pages/saved_page.dart';
import '../pages/wallet_page.dart';
import 'look.dart';
import 'small.dart';

/// The ways to news, orders, money and saved items.
class DealLinks extends StatelessWidget {
  const DealLinks({super.key, required this.deals, required this.photoPicker});

  final Deals deals;
  final PhotoPicker photoPicker;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    return ListenableBuilder(
      listenable: deals,
      builder: (BuildContext context, Widget? child) => Sheet(
        padding: EdgeInsets.zero,
        child: Column(
          children: <Widget>[
            _link(
              context,
              Icons.notifications_none,
              texts.myNews,
              NewsPage(deals: deals),
              deals.newsNew,
            ),
            const Divider(height: 1),
            _link(
              context,
              Icons.receipt_long_outlined,
              texts.myOrders,
              OrdersPage(deals: deals),
            ),
            const Divider(height: 1),
            _link(
              context,
              Icons.account_balance_wallet_outlined,
              texts.myWallet,
              WalletPage(deals: deals),
            ),
            const Divider(height: 1),
            _link(
              context,
              Icons.bookmark_border,
              texts.savedTitle,
              SavedPage(shop: deals.shop, photoPicker: photoPicker),
            ),
          ],
        ),
      ),
    );
  }

  Widget _link(
    BuildContext context,
    IconData icon,
    String label,
    Widget page, [
    int count = 0,
  ]) {
    final ink = Look.of(context).ink;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => openPageLater(context, page),
        child: Padding(
          padding: const EdgeInsetsDirectional.all(16),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 22, color: ink.ink2),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              if (count > 0)
                Semantics(
                  label: Texts.of(context).countNew(count),
                  excludeSemantics: true,
                  child: CountMark(count: count),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
