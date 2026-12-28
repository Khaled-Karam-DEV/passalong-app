import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/parts/item_gallery.dart';
import 'package:passalong/parts/look.dart';

import 'deal_fixtures.dart';
import 'test_fixtures.dart';

void main() {
  Future<Texts> show(WidgetTester tester, {String language = 'en'}) async {
    final deals = await makeDeals(FakeServer());
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme(),
        locale: Locale(language),
        localizationsDelegates: Texts.localizationsDelegates,
        supportedLocales: Texts.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ItemGallery(
              item: Item.fromJson(sampleItemMap()),
              shop: deals.shop,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final texts = lookupTexts(Locale(language));
    expect(find.text(texts.photoCounter(1, 2)), findsOneWidget);
    return texts;
  }

  for (final (language, toNext) in const <(String, double)>[
    ('en', -300),
    ('ar', 300),
  ]) {
    for (final kind in const <PointerDeviceKind>[
      PointerDeviceKind.touch,
      PointerDeviceKind.mouse,
    ]) {
      testWidgets('photos are pulled with ${kind.name} ($language)', (
        tester,
      ) async {
        final texts = await show(tester, language: language);
        await tester.fling(
          find.byType(PageView),
          Offset(toNext, 0),
          1500,
          deviceKind: kind,
        );
        await tester.pumpAndSettle();
        expect(find.text(texts.photoCounter(2, 2)), findsOneWidget);
      });
    }

    testWidgets('photos are turned with the buttons ($language)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final texts = await show(tester, language: language);
      final next = find.byTooltip(texts.photoNext);
      final before = find.byTooltip(texts.photoBefore);
      // In Arabic the next photo is on the left.
      expect(
        tester.getCenter(next).dx > tester.getCenter(before).dx,
        language == 'en',
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text(texts.photoCounter(2, 2)), findsOneWidget);
      await tester.tap(before);
      await tester.pumpAndSettle();
      expect(find.text(texts.photoCounter(1, 2)), findsOneWidget);
      handle.dispose();
    });
  }

  testWidgets('photos are turned with the keyboard', (tester) async {
    final texts = await show(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text(texts.photoCounter(2, 2)), findsOneWidget);
  });
}
