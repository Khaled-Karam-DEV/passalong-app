import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/deals.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import '../parts/deal_text.dart';
import '../parts/format.dart';
import '../parts/live_list.dart';
import '../parts/look.dart';
import '../parts/small.dart';
import 'order_page.dart';
import 'talk_page.dart';
import 'item_page.dart';
import '../data/photo_picker.dart';

class NewsPage extends StatelessWidget {
  const NewsPage({super.key, required this.deals});

  final Deals deals;

  Future<void> _see(BuildContext context) async {
    if (ModalRoute.of(context)?.isCurrent == false || deals.newsNew == 0) {
      return;
    }
    try {
      await deals.seeNews();
    } on ApiProblem {
      // They stay new until the next opening.
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(texts.newsTitle)),
      body: SafeArea(
        child: LiveList<News>(
          deals: deals,
          load: (String? cursor) => deals.newsPage(cursor: cursor),
          idOf: (News news) => news.id,
          empty: texts.newsEmpty,
          onLoaded: () => unawaited(_see(context)),
          row: _row,
        ),
      ),
    );
  }

  Widget _row(BuildContext context, News news) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final orderId = news.orderId;
    final talkId = news.talkId;
    return Sheet(
      padding: const EdgeInsetsDirectional.all(12),
      onTap: orderId != null
          ? () => openPageLater(
              context,
              OrderPage(deals: deals, orderId: orderId, withTalk: true),
            )
          : talkId != null
          ? () => openPageLater(context, TalkPage(deals: deals, talkId: talkId))
          : () => openPageLater(
              context,
              ItemPage(
                itemId: news.item.id,
                shop: deals.shop,
                photoPicker: DevicePhotoPicker(),
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            newsText(news, deals.shop.rules.currency, texts),
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: news.seen ? FontWeight.w400 : FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: <InlineSpan>[
                if (!news.seen)
                  TextSpan(
                    text: '${texts.newsUnseen} · ',
                    style: TextStyle(
                      color: ink.stamp,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                TextSpan(
                  text: formatMoment(news.at, Localizations.localeOf(context)),
                ),
              ],
            ),
            style: theme.textTheme.bodySmall?.copyWith(color: ink.ink2),
          ),
        ],
      ),
    );
  }
}
