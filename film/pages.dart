// Pages that stand still, for many phones at once. How to run it: moves.dart
import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/news_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/talk_page.dart';
import 'package:passalong/pages/wallet_page.dart';

import 'kit.dart';

void main() {
  // Many phones at once: pages that stand still.
  void page(
    String name,
    Future<void> Function(Visitor visitor) act, {
    String language = 'en',
    ThemeMode mode = ThemeMode.light,
    DemoPersonKind? as = omar,
    Future<void> Function(Visitor visitor)? before,
  }) => testWidgets('take $name.', (WidgetTester tester) async {
    final visitor = await Visitor.open(
      tester,
      language: language,
      mode: mode,
      as: as,
      before: before,
    );
    await act(visitor);
    await visitor.settle(80);
    await still(tester, '${setting('FOOTAGE')}/$name.png', ratio: 2);
    await visitor.end();
  });

  Future<void> show(Visitor visitor, String title) {
    final start = visitor.start;
    return visitor.goTo(
      ItemPage(
        itemId: visitor.thingCalled(title),
        shop: start.shop,
        photoPicker: start.photoPicker,
      ),
    );
  }

  page('first-en', (_) async {});
  page('first-ar', (_) async {}, language: 'ar', mode: ThemeMode.dark);
  page('coat', (Visitor visitor) => show(visitor, 'Wool coat, dark green'));
  page(
    'camera',
    (Visitor visitor) => show(visitor, '35 mm film camera'),
    mode: ThemeMode.dark,
  );
  page('oud', (Visitor visitor) => show(visitor, 'عود دمشقي'), language: 'ar');
  page(
    'guitar',
    (Visitor visitor) => show(visitor, 'جيتار كلاسيك للمبتدئين'),
    language: 'ar',
    mode: ThemeMode.dark,
  );
  page('talk', (Visitor visitor) async {
    final mirror = visitor.thingCalled('Round rattan mirror');
    final talk =
        visitor.does(omar, 'POST', '/api/items/$mirror/talk')['id']! as String;
    for (final (index, (who, words)) in const <(DemoPersonKind, String)>[
      (omar, 'Hello! Is the mirror still there?'),
      (nadia, 'Yes, it is. No scratch.'),
      (omar, 'I would pick it up on Friday.'),
    ].indexed) {
      visitor.does(who, 'POST', '/api/talks/$talk/messages', <String, Object?>{
        'clientId': 'film-$index',
        'body': words,
      });
    }
    visitor.does(
      omar,
      'POST',
      '/api/items/$mirror/offers',
      const <String, Object?>{'amount': 3000},
    );
    await visitor.goTo(TalkPage(deals: visitor.start.deals, talkId: talk));
  }, as: nadia);
  page(
    'wallet',
    (Visitor visitor) => visitor.goTo(WalletPage(deals: visitor.start.deals)),
    as: nadia,
    mode: ThemeMode.dark,
    before: (Visitor visitor) async => visitor.sale(until: 'right'),
  );
  page(
    'news',
    (Visitor visitor) => visitor.goTo(NewsPage(deals: visitor.start.deals)),
    as: nadia,
    before: (Visitor visitor) async => visitor.sale(until: 'right'),
  );
  page('done', (Visitor visitor) async {
    final order = visitor.sale(until: 'right');
    await visitor.goTo(
      OrderPage(deals: visitor.start.deals, orderId: order, withTalk: true),
    );
  });
}
