import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/start_page.dart';

import 'visit.dart';
import 'walk.dart';

const List<String> _broken = <String>[
  '/no/such/page',
  '/no/such/page?x=%E0%A4%A',
  '/%%%',
  '/items/../../../etc',
  '/عنوان/خطأ',
  'no slash at all',
];

void main() {
  for (final address in _broken) {
    testWidgets('opened at "$address" the app begins on its first page', (
      tester,
    ) async {
      tester.platformDispatcher.defaultRouteNameTestValue = address;
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      final visit = await Visit.begin(tester);
      // While developing Flutter says that it does not know the address.
      final said = tester.takeException();
      expect('$said', anyOf('null', contains('initial route')));
      expect(find.byType(StartPage), findsOneWidget);
      expect(find.textContaining(chair), findsWidgets);
      await visit.end();
    });
  }

  testWidgets('a broken address in an open app changes nothing', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    await visit.openThing(chair);
    for (final address in _broken) {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.navigation.name,
        const JSONMethodCodec().encodeMethodCall(
          MethodCall('pushRouteInformation', <String, Object?>{
            'location': address,
            'state': null,
          }),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      // Flutter itself stumbles over half a letter, before the app is asked.
      final said = tester.takeException();
      expect(said, address.contains('%E0%A4%A') ? anything : isNull);
      expect(find.byType(ItemPage), findsOneWidget, reason: address);
    }
    await visit.back();
    expect(find.byType(StartPage), findsOneWidget);
    await visit.end();
  });
}
