import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';

import 'visit.dart';

const Size _phone = Size(412, 915);
const double _keyboard = 340;

/// Writes in [field] while it stands low on the page, as on a real phone, and
/// looks whether the button below it can still be pressed.
Future<void> _write(Visit visit, Finder field, String button) async {
  final tester = visit.tester;
  final send = find.widgetWithText(FilledButton, button);
  await Scrollable.ensureVisible(tester.element(send), alignment: 1);
  await tester.pumpAndSettle();
  await tester.showKeyboard(field);
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
  await tester.pumpAndSettle();
  final free = _phone.height - _keyboard;
  expect(tester.getRect(field).top, greaterThan(0), reason: button);
  expect(tester.getRect(send).bottom, lessThanOrEqualTo(free), reason: button);
  expect(send.hitTestable(), findsOneWidget, reason: button);
  tester.view.resetViewInsets();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

void main() {
  for (final language in <String>['en', 'ar']) {
    testWidgets('the keyboard of the phone hides no button, $language', (
      tester,
    ) async {
      final visit = await Visit.begin(tester, language: language, size: _phone);
      final texts = visit.texts;
      Finder labeled(String label) => find.widgetWithText(TextField, label);

      await visit.be('Omar');
      await visit.openThing(thing);
      await visit.say(texts.buySayPrice);
      await _write(visit, labeled(texts.buyPriceLabel), texts.buySendPrice);
      await visit.end();
    });
  }

  testWidgets('after a choice the keyboard does not come back', (tester) async {
    final visit = await Visit.begin(tester, size: _phone);
    final texts = visit.texts;
    await visit.be('Omar');
    await visit.say(texts.navPutUp);
    await tester.showKeyboard(find.widgetWithText(TextField, texts.fieldTitle));
    tester.testTextInput.enterText('Yellow chair');
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    await visit.say(texts.chooseCategory);
    await visit.say('Books and music');
    // It would lie over the next question.
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.text('Yellow chair'), findsOneWidget);
    await visit.end();
  });

  testWidgets('it hides no button on the way of a sale', (tester) async {
    final visit = await Visit.begin(tester, size: _phone);
    final texts = visit.texts;
    Finder labeled(String label) => find.widgetWithText(TextField, label);

    await buyTheMirror(visit);
    await visit.goOnAs('Nadia Selim');
    await _write(visit, labeled(texts.orderTracking), texts.orderSent);
    await visit.say(texts.orderSent);
    await visit.goOnAs('Omar Haddad');
    await visit.press(find.widgetWithText(FilledButton, texts.orderRight));
    await visit.say(texts.sure);
    await _write(visit, labeled(texts.reviewWords), texts.reviewSend);
    await visit.goOnAs('Nadia Selim');
    while (find.byType(BackButton).evaluate().isNotEmpty) {
      await visit.back();
    }
    await visit.say(texts.navMine);
    await visit.say(texts.walletTitle);
    await _write(
      visit,
      labeled(texts.walletPayoutAmount),
      texts.walletPayoutSend,
    );
    await visit.end();
  });
}
