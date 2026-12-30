// The four pictures of the read me, from the real app:
//   flutter test film/docs.dart
import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/parts/item_photo.dart';

import 'kit.dart';

void main() {
  void page(
    String name,
    Future<void> Function(Visitor visitor) act, {
    String language = 'en',
    ThemeMode mode = ThemeMode.light,
  }) => testWidgets('picture $name', (WidgetTester tester) async {
    final visitor = await Visitor.open(
      tester,
      language: language,
      mode: mode,
      as: omar,
      size: const Size(360, 800),
      // Without the empty room where a phone shows the time.
      before: (Visitor visitor) async => tester.view
        ..padding = FakeViewPadding.zero
        ..viewPadding = FakeViewPadding.zero,
    );
    await act(visitor);
    await visitor.settle(120);
    await still(tester, 'docs/$name.png', ratio: 1.5);
    await visitor.end();
  });

  page('first-page', (_) async {});
  page(
    'arabic-dark',
    (Visitor visitor) => visitor.goTo(
      ItemPage(
        itemId: visitor.thingCalled('عود دمشقي'),
        shop: visitor.start.shop,
        photoPicker: visitor.start.photoPicker,
      ),
    ),
    language: 'ar',
    mode: ThemeMode.dark,
  );
  page('thing', (Visitor visitor) async {
    await visitor.press(find.byType(ItemPhoto).first);
  });
  page('order', (Visitor visitor) async {
    final order = visitor.sale(until: 'right');
    await visitor.goTo(
      OrderPage(deals: visitor.start.deals, orderId: order, withTalk: true),
    );
  });
}
