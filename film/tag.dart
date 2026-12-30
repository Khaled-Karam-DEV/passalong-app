// The large tag for the slowest moment of the film. How to run it: moves.dart
import 'dart:io';
import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/parts/look.dart';
import 'package:passalong/parts/tag.dart';

import 'kit.dart';

void main() {
  // The tag of the chair, so sharp that a stamp fills the picture. It is the
  // tag of the app, with the owners the shop knows, and nothing around it.
  testWidgets('take tag.', (WidgetTester tester) async {
    late String id;
    final visitor = await Visitor.open(
      tester,
      as: omar,
      before: (Visitor visitor) async {
        id = visitor.thingCalled(chair);
        visitor.sale(until: 'right');
      },
    );
    final thing = await visitor.start.shop.getItem(id);
    await tester.pumpWidget(const SizedBox());
    final since = visitor.now();
    tester.view
      ..physicalSize = const Size(470, 150) * 3
      ..padding = FakeViewPadding.zero
      ..viewPadding = FakeViewPadding.zero;
    await tester.pumpWidget(
      RepaintBoundary(
        key: lens,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: lightTheme(),
          localizationsDelegates: Texts.localizationsDelegates,
          supportedLocales: Texts.supportedLocales,
          home: Material(
            type: MaterialType.transparency,
            child: Center(
              child: Tag(
                text: r'$120',
                size: TagSize.large,
                owners: <Owner>[
                  ...thing.owners,
                  Owner(name: 'Omar', town: 'Alexandria', since: since),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final folder = Directory('${setting('FOOTAGE')}/tag');
    if (folder.existsSync()) {
      folder.deleteSync(recursive: true);
    }
    for (var i = 0; i < 52; i++) {
      final number = '$i'.padLeft(3, '0');
      await still(tester, '${folder.path}/$number.png', ratio: 14);
      await tester.pump(picture);
    }
    await visitor.end();
  }, timeout: const Timeout(Duration(minutes: 9)));
}
