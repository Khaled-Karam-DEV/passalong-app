// Films the real app at 60 pictures a second, without a camera. All of it, and
// the three files run side by side:
//   FFMPEG=path/to/ffmpeg FOOTAGE=folder flutter test film/moves.dart film/pages.dart film/tag.dart
// One take: add --plain-name "take pay."
import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/parts/item_photo.dart';

import 'kit.dart';

void main() {
  void take(String name, Future<void> Function(WidgetTester, Camera) act) =>
      testWidgets(
        'take $name.',
        (WidgetTester tester) => act(tester, Camera(tester, name)),
        timeout: const Timeout(Duration(minutes: 9)),
      );

  // The chair is opened, and its tag swings.
  take('open', (WidgetTester tester, Camera camera) async {
    final visitor = await Visitor.open(tester, as: omar);
    final thing = find.byType(ItemPhoto).first;
    // Once before the camera runs, so that the large photo is there.
    await tester.tap(thing);
    await visitor.settle(60);
    await visitor.back();
    await visitor.settle(60);
    await camera.roll();
    await camera.shoot(70);
    await camera.tap(thing, 'open');
    await camera.shoot(150);
    await camera.done();
    await visitor.end();
  });

  // "Buy it", the page to pay, and it is paid.
  take('pay', (WidgetTester tester, Camera camera) async {
    final visitor = await Visitor.open(tester, as: omar);
    await visitor.press(find.textContaining('Mustard armchair'));
    await camera.roll();
    await camera.shoot(40);
    await camera.tap(find.textContaining('Buy it for'), 'buy');
    await camera.shoot(80);
    await camera.tap(find.byType(FilledButton).last, 'pay');
    await camera.shoot(170);
    await camera.done();
    await visitor.end();
  });

  // The seller hands it over. She likes it dark.
  take('hand', (WidgetTester tester, Camera camera) async {
    late String order;
    final visitor = await Visitor.open(
      tester,
      as: nadia,
      mode: ThemeMode.dark,
      before: (Visitor visitor) async => order = visitor.sale(until: 'paid'),
    );
    await visitor.goTo(
      OrderPage(deals: visitor.start.deals, orderId: order, withTalk: true),
    );
    await camera.roll();
    await camera.shoot(60);
    await camera.tap(find.text(visitor.texts.orderHandedOver), 'hand');
    await camera.shoot(170);
    await camera.done();
    await visitor.end();
  });

  // The phone of the buyer hears of it by itself. Then all is right.
  take('right', (WidgetTester tester, Camera camera) async {
    late String order;
    final visitor = await Visitor.open(
      tester,
      as: omar,
      before: (Visitor visitor) async => order = visitor.sale(until: 'paid'),
    );
    final texts = visitor.texts;
    await visitor.goTo(
      OrderPage(deals: visitor.start.deals, orderId: order, withTalk: true),
    );
    await camera.roll();
    await camera.shoot(60);
    camera.mark('hears');
    visitor.does(
      nadia,
      'POST',
      '/api/orders/$order/send',
      const <String, Object?>{'tracking': ''},
    );
    await camera.shoot(170);
    await camera.tap(
      find.widgetWithText(FilledButton, texts.orderRight),
      'right',
    );
    await camera.shoot(60);
    await camera.tap(find.text(texts.sure), 'sure');
    await camera.shoot(150);
    await camera.done();
    await visitor.end();
  });
}
