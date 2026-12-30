// One sharp picture of each page that the film shows, to look at first:
//   LOOKS=folder flutter test film/look.dart
import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/models.dart';

import 'kit.dart';

void main() {
  testWidgets('a sale', (WidgetTester tester) async {
    final out = setting('LOOKS');
    final visitor = await Visitor.open(tester, as: DemoPersonKind.buyer);
    final texts = visitor.texts;
    await still(tester, '$out/01-first.png', ratio: 1.5);
    await visitor.press(find.textContaining('Mustard armchair'));
    await still(tester, '$out/02-thing.png', ratio: 1.5);
    await visitor.press(find.textContaining('Buy it for'));
    await still(tester, '$out/03-pay.png', ratio: 1.5);
    await visitor.press(find.byType(FilledButton).last);
    await still(tester, '$out/05-paid.png', ratio: 1.5);
    final order =
        visitor.does(
              DemoPersonKind.seller,
              'GET',
              '/api/me/orders',
              null,
              const <String, String>{'side': 'selling'},
            )['orders']!
            as List<Object?>;
    final id = (order.first! as Json)['id']! as String;
    visitor.does(
      DemoPersonKind.seller,
      'POST',
      '/api/orders/$id/send',
      const <String, Object?>{'tracking': ''},
    );
    await visitor.settle();
    await still(tester, '$out/06-met.png', ratio: 1.5);
    await visitor.press(find.widgetWithText(FilledButton, texts.orderRight));
    await still(tester, '$out/07-sure.png', ratio: 1.5);
    await visitor.say(texts.sure);
    await still(tester, '$out/08-right.png', ratio: 1.5);
    await visitor.say(texts.orderPass);
    await still(tester, '$out/09-pass.png', ratio: 1.5);
    await visitor.end();
  });
}
