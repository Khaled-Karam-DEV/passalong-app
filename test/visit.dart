import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market.dart' show MemoryJournal;
import 'package:passalong/app.dart';
import 'package:passalong/data/choices.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/demo/demo.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/talk_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_fixtures.dart';

/// Somebody who tries the demo, from the first page to the last.
class Visit {
  Visit(this.tester, this.demo, this.tokens, this.journal, this.texts);

  final WidgetTester tester;
  final Demo demo;
  final MemoryTokenStore tokens;
  final MemoryJournal journal;
  final Texts texts;

  Future<void> back() async {
    // The tooltip is in the language of the app, so look for the button.
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
  }

  static Future<Visit> begin(
    WidgetTester tester, {
    String language = 'en',
    Size size = const Size(400, 900),
    double letters = 1,
    ThemeMode mode = ThemeMode.light,
    MemoryJournal? journal,
    MemoryTokenStore? tokens,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = letters;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final kept = journal ?? MemoryJournal();
    final store = tokens ?? MemoryTokenStore();
    final demo = await Demo.open(
      bundle: DiskFiles(),
      journal: kept,
      tokens: store,
    );
    final choices = await Choices.load();
    await choices.setLocale(Locale(language));
    await choices.setThemeMode(mode);
    addTearDown(choices.dispose);
    await tester.pumpWidget(
      App(
        key: UniqueKey(),
        choices: choices,
        api: demo.api,
        tokenStore: demo.tokens,
        cache: MemoryCache(),
        photoPicker: FakePhotoPicker(),
        demo: demo,
      ),
    );
    await tester.pumpAndSettle();
    return Visit(tester, demo, store, kept, lookupTexts(Locale(language)));
  }

  /// Closes the app, so that no timer is left.
  Future<void> end() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  }

  Future<void> press(Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> say(String text) => press(find.text(text));

  Future<void> be(String name) async {
    await say(texts.demoOpen);
    await press(find.textContaining(name));
  }

  Future<void> goOnAs(String name) =>
      press(find.text(texts.demoGoOnAs('\u2068$name\u2069')));

  /// Presses what stands further down on a small page, or further [up].
  Future<void> scrollTo(Finder finder, {bool up = false}) async {
    await tester.scrollUntilVisible(
      finder,
      up ? -100 : 100,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await press(finder);
  }

  Future<void> openThing(String title) async {
    await tester.scrollUntilVisible(
      find.textContaining(title),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await press(find.textContaining(title));
  }
}

const String thing = 'Round rattan mirror';

/// Omar offers 30, Nadia takes it, Omar pays. Ends on the order, as Omar.
Future<void> buyTheMirror(Visit visit) async {
  final texts = visit.texts;
  await visit.be('Omar');
  await visit.openThing(thing);
  await visit.say(texts.buySayPrice);
  await visit.tester.enterText(find.byType(TextField).first, '30');
  await visit.say(texts.buySendPrice);
  expect(find.byType(TalkPage), findsOneWidget);
  await visit.goOnAs('Nadia Selim');
  await visit.say(texts.offerTake);
  await visit.goOnAs('Omar Haddad');
  await visit.say(texts.talkSeeOrder);
  expect(find.byType(OrderPage), findsOneWidget);
  await visit.press(find.textContaining(firstWords(texts)));
  await visit.say(texts.payFill);
  await visit.press(find.widgetWithText(FilledButton, payLabel(visit)));
}

String payLabel(Visit visit) {
  final button = visit.tester
      .widgetList<FilledButton>(find.byType(FilledButton))
      .last;
  return (button.child! as Text).data!;
}

/// The words of the pay button before the amount.
String firstWords(Texts texts) => texts.orderPay('#').split('#').first.trim();
