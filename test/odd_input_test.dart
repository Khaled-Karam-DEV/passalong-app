import 'dart:async';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/deals.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/pages/sign_in_page.dart';
import 'package:passalong/pages/start_page.dart';
import 'package:passalong/pages/talk_page.dart';
import 'package:passalong/parts/format.dart';

import 'visit.dart';

/// What people write and paste into a field for money. No price: refused.
const Map<String, int?> _prices = <String, int?>{
  '30': 3000,
  '  30  ': 3000,
  '30.5': 3050,
  '30,50': 3050,
  '٣٠': 3000,
  '٣٠٫٥': 3050,
  '۳۰': 3000,
  // Copied from a page of the app, with the marks that nobody sees.
  r'$30': 3000,
  '\u2068\$30.50\u2069': 3050,
  '\u200E30\u200F': 3000,
  r'30 $': 3000,
  '': null,
  '   ': null,
  '0': null,
  '-30': null,
  '30.999': null,
  // One and a half, not one thousand five hundred.
  '١٫٥٠٠': null,
  '3e1': null,
  '30 or 31': null,
  r'$': null,
  r'$$30': null,
  '30.5.1': null,
  '99999999999999999999999999': null,
  'thirty': null,
  '🙂': null,
};

final String _thousand = 'x' * 1000;

Deals _deals(WidgetTester tester) =>
    tester.widget<StartPage>(find.byType(StartPage, skipOffstage: false)).deals;

void main() {
  test('money is read the way people write it', () {
    for (final MapEntry(key: text, value: amount) in _prices.entries) {
      final read = parseMoney(text, 'USD');
      expect(read == 0 ? null : read, amount, reason: '"$text"');
    }
  });

  testWidgets('an odd price sends the right offer or none, and says why', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    final texts = visit.texts;
    await visit.be('Omar');
    await visit.openThing(thing);
    await visit.say(texts.buySayPrice);
    for (final MapEntry(key: text, value: amount) in _prices.entries) {
      if (amount != null) {
        continue;
      }
      await tester.enterText(find.byType(TextField).first, text);
      await visit.press(find.widgetWithText(FilledButton, texts.buySendPrice));
      expect(find.byType(ItemPage), findsOneWidget, reason: '"$text"');
      final field = tester.widget<TextField>(find.byType(TextField).first);
      expect(field.decoration!.errorText, isNotNull, reason: '"$text"');
      expect((await tester.runAsync(_deals(tester).talks))!.rows, isEmpty);
    }
    await tester.enterText(find.byType(TextField).first, '\u2068\$30.50\u2069');
    await visit.press(find.widgetWithText(FilledButton, texts.buySendPrice));
    expect(find.byType(TalkPage), findsOneWidget);
    expect(find.textContaining(r'$30.50'), findsWidgets);
    await visit.end();
  });

  testWidgets('a message of spaces is none, and a long or odd one fits', (
    tester,
  ) async {
    final visit = await Visit.begin(tester, size: const Size(320, 700));
    final texts = visit.texts;
    await visit.be('Omar');
    await visit.openThing(thing);
    await visit.scrollTo(find.text(texts.buyAsk));
    expect(find.byType(TalkPage), findsOneWidget);
    final talk = tester.widget<TalkPage>(find.byType(TalkPage)).talkId;
    Future<List<String>> said() async => <String>[
      for (final one in (await tester.runAsync(
        () => _deals(tester).messages(talk),
      ))!.rows)
        one.body,
    ];
    for (final nothing in const <String>['', '   ', '\n\n', '\u200B\u200F']) {
      await tester.enterText(find.byType(TextField).last, nothing);
      await visit.press(find.byIcon(Icons.send));
      expect(await said(), isEmpty, reason: nothing.runes.toString());
      expect(tester.takeException(), isNull);
    }
    final odd = <String>[
      _thousand,
      '🙂👨‍👩‍👧‍👦',
      '<b>50% off</b> {name} \$1 \\n %s',
      'مرحبا 123 hello',
    ];
    for (final words in odd) {
      await tester.enterText(find.byType(TextField).last, words);
      await visit.press(find.byIcon(Icons.send));
      expect(tester.takeException(), isNull);
      expect((await said()).toSet(), contains(words));
    }
    // What turns text around is taken out.
    await tester.enterText(find.byType(TextField).last, 'a\u202Eb\u2069c');
    await visit.press(find.byIcon(Icons.send));
    expect((await said()).toSet(), contains('abc'));
    expect(await said(), hasLength(odd.length + 1));
    await visit.end();
  });

  testWidgets('a thing never goes up with the price from before', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    final texts = visit.texts;
    await visit.be('Omar');
    await visit.say(texts.navPutUp);
    final page = find.byType(PutUpPage);
    final price = find.descendant(
      of: page,
      matching: find.widgetWithText(TextField, texts.fieldPrice('USD')),
    );
    final title = find.descendant(
      of: page,
      matching: find.widgetWithText(TextField, texts.fieldTitle),
    );
    Future<Item> kept() async => (await tester.runAsync(
      () => _deals(tester).shop.getMyItems(),
    ))!.items.firstWhere((one) => one.state == ItemState.draft);

    await tester.ensureVisible(title);
    await tester.enterText(title, '\u202E 🙂 ${'y' * 1000}');
    await tester.ensureVisible(price);
    await tester.enterText(price, '30');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect((await kept()).price, 3000);
    expect((await kept()).title.runes.length, lessThanOrEqualTo(80));

    await tester.enterText(price, 'thirty five');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(price).decoration!.errorText,
      isNotNull,
      reason: 'The field must say that this is no price',
    );
    await visit.press(
      find.descendant(of: page, matching: find.byType(FilledButton)).last,
    );
    expect(tester.widget<TextField>(price).controller!.text, 'thirty five');
    expect((await kept()).state, ItemState.draft);
    await visit.end();
  });

  testWidgets('a live thing is not saved with a price that is none', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    final texts = visit.texts;
    await visit.be('Nadia');
    final start = tester.widget<StartPage>(find.byType(StartPage));
    final own = (await tester.runAsync(
      () => start.shop.getMyItems(),
    ))!.items.firstWhere((one) => one.title == thing);
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .push<void>(
            MaterialPageRoute<void>(
              builder: (_) => PutUpPage(
                shop: start.shop,
                photoPicker: start.photoPicker,
                editingItem: own,
              ),
            ),
          ),
    );
    await tester.pumpAndSettle();
    final price = find.widgetWithText(TextField, texts.fieldPrice('USD'));
    await tester.ensureVisible(price);
    await tester.enterText(price, 'thirty five');
    await visit.press(find.byType(FilledButton).last);
    // Still here, with the words and the reason, and nothing has changed.
    final field = tester.widget<TextField>(price);
    expect(field.controller!.text, 'thirty five');
    expect(field.decoration!.errorText, isNotNull);
    final now = (await tester.runAsync(() => start.shop.getItem(own.id)))!;
    expect((now.price, now.version), (own.price, own.version));
    await visit.end();
  });

  testWidgets('who joins with odd words is told what is missing', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    final start = tester.widget<StartPage>(find.byType(StartPage));
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    navigator
        .push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => SignInPage(
              session: start.session,
              shop: start.shop,
              initialJoin: true,
            ),
          ),
        )
        .ignore();
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    Future<void> join(List<String> words) async {
      for (final (index, text) in words.indexed) {
        await tester.ensureVisible(fields.at(index));
        await tester.enterText(fields.at(index), text);
      }
      await visit.press(find.byType(FilledButton).last);
      expect(tester.takeException(), isNull);
    }

    expect(fields, findsNWidgets(4));
    for (final odd in <List<String>>[
      <String>['   ', '   ', '   ', '   '],
      <String>['no address', 'x', '\u200B', '🙂'],
      <String>['a@b', _thousand, _thousand, _thousand],
    ]) {
      await join(odd);
      expect(find.byType(SignInPage), findsOneWidget);
      expect(start.session.isSignedIn, isFalse);
      expect(
        tester
            .widgetList<TextField>(fields)
            .where((one) => one.decoration!.errorText != null),
        isNotEmpty,
      );
    }
    await visit.end();
  });
}
