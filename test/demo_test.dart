import 'dart:io';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market.dart' show Ledger, MemoryJournal;
import 'package:passalong/app.dart';
import 'package:passalong/data/choices.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/demo/demo.dart';
import 'package:passalong/demo/demo_page.dart';
import 'package:passalong/demo/file_journal.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/pay_page.dart';
import 'package:passalong/pages/start_page.dart';
import 'package:passalong/pages/talk_page.dart';
import 'package:passalong/parts/stamp.dart';
import 'package:passalong/parts/tag.dart';
import 'package:passalong/parts/top_choices.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_fixtures.dart';

class _Visit {
  _Visit(this.tester, this.demo, this.tokens, this.journal, this.texts);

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

  static Future<_Visit> begin(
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
    return _Visit(tester, demo, store, kept, lookupTexts(Locale(language)));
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

class _FullPhone extends MemoryJournal {
  bool isFull = false;

  @override
  Future<void> add(String line) async => isFull
      ? throw const FileSystemException('No space left')
      : await super.add(line);
}

const String thing = 'Round rattan mirror';

/// Omar offers 30, Nadia takes it, Omar pays. Ends on the order, as Omar.
Future<void> _buyTheMirror(_Visit visit) async {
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
  await visit.press(find.textContaining(_firstWords(texts)));
  await visit.say(texts.payFill);
  await visit.press(find.widgetWithText(FilledButton, _payLabel(visit)));
}

String _payLabel(_Visit visit) {
  final button = visit.tester
      .widgetList<FilledButton>(find.byType(FilledButton))
      .last;
  return (button.child! as Text).data!;
}

/// The words of the pay button before the amount.
String _firstWords(Texts texts) => texts.orderPay('#').split('#').first.trim();

void main() {
  for (final language in const <String>['en', 'ar']) {
    testWidgets('a whole sale inside the app ($language)', (tester) async {
      final visit = await _Visit.begin(tester, language: language);
      final texts = visit.texts;
      expect(find.text(texts.demoBar), findsOneWidget);
      await _buyTheMirror(visit);

      final held = visit.demo.market.ledger.balances;
      final hold = held.entries.where(
        (one) => one.key.startsWith('hold:') && one.value > 0,
      );
      // The one of the start with a problem, and this one.
      expect(hold, hasLength(2));

      await visit.goOnAs('Nadia Selim');
      await visit.say(texts.orderSent);
      await visit.goOnAs('Omar Haddad');
      // The same words also name a step above.
      await visit.press(find.widgetWithText(FilledButton, texts.orderRight));
      await visit.say(texts.sure);
      expect(find.text(texts.orderPass), findsOneWidget);
      expect(
        visit.demo.market.ledger.balances.entries.where(
          (one) => one.key.startsWith('hold:') && one.value > 0,
        ),
        hasLength(1),
      );
      expect(
        visit.demo.market.ledger.transfers.last.lines.values,
        containsAll(<int>[3000 + 900]),
      );
      expect(tester.takeException(), isNull);
      await visit.end();
    });

    testWidgets('who meets sends nothing ($language)', (tester) async {
      final visit = await _Visit.begin(tester, language: language);
      final texts = visit.texts;
      await visit.be('Omar');
      await visit.openThing('Mustard armchair, 1960s');
      await visit.press(find.byType(FilledButton).first);
      await visit.press(find.widgetWithText(FilledButton, _payLabel(visit)));
      expect(
        find.text(texts.orderNowMeetBuying('Nadia Selim')),
        findsOneWidget,
      );
      expect(find.text(texts.orderStepSent), findsNothing);
      await visit.goOnAs('Nadia Selim');
      await visit.say(texts.orderHandedOver);
      expect(
        find.text(texts.orderNowMetSelling('Omar Haddad')),
        findsOneWidget,
      );
      expect(find.text(texts.orderStepSent), findsNothing);
      expect(find.text(texts.orderEventSent), findsNothing);
      expect(find.text(texts.payHandOver), findsOneWidget);
      await visit.goOnAs('Omar Haddad');
      await visit.press(find.widgetWithText(FilledButton, texts.orderRight));
      await visit.say(texts.sure);
      // It is over, so nobody is asked to meet any more.
      expect(find.text(texts.payHandOver), findsNothing);
      await visit.end();
    });

    for (final (size, letters) in const <(Size, double)>[
      (Size(400, 900), 1),
      (Size(320, 640), 2),
    ]) {
      testWidgets('"it is right" brings the new stamp in sight '
          '($language, ${size.width.round()} px)', (tester) async {
        final visit = await _Visit.begin(
          tester,
          language: language,
          size: size,
          letters: letters,
        );
        final texts = visit.texts;
        await visit.be('Omar');
        await visit.openThing('Mustard armchair, 1960s');
        await visit.scrollTo(find.byType(FilledButton));
        await visit.scrollTo(
          find.descendant(
            of: find.byType(PayPage),
            matching: find.byType(FilledButton),
          ),
        );
        await visit.scrollTo(
          find.text(texts.demoGoOnAs('\u2068Nadia Selim\u2069')),
          up: true,
        );
        await visit.scrollTo(
          find.widgetWithText(FilledButton, texts.orderHandedOver),
        );
        await visit.scrollTo(
          find.text(texts.demoGoOnAs('\u2068Omar Haddad\u2069')),
          up: true,
        );
        await visit.scrollTo(
          find.widgetWithText(FilledButton, texts.orderRight),
        );
        expect(find.byType(Tag), findsNothing);
        await visit.say(texts.sure);
        final tag = find.byType(Tag);
        expect(
          <String>[
            for (final owner in tester.widget<Tag>(tag).owners) owner.name,
          ],
          <String>['Salma', 'Tomás', 'Nadia', 'Omar'],
        );
        // Without a finger on the screen, all of it can be seen.
        final list = tester.getRect(
          find.ancestor(of: tag, matching: find.byType(ListView)),
        );
        final seen = tester.getRect(
          find.descendant(of: tag, matching: find.byType(OwnerStamp)).last,
        );
        expect(list.expandToInclude(seen), list);
        expect(tester.takeException(), isNull);
        await visit.end();
      });
    }

    testWidgets('all of it fits 320 px with double letters ($language)', (
      tester,
    ) async {
      final visit = await _Visit.begin(
        tester,
        language: language,
        size: const Size(320, 640),
        letters: 2,
      );
      final texts = visit.texts;
      await visit.say(texts.demoOpen);
      expect(find.byType(DemoPage), findsOneWidget);
      await tester.fling(
        find.byType(ListView).last,
        const Offset(0, -3000),
        3000,
      );
      await tester.pumpAndSettle();
      await visit.back();
      await tester.pumpAndSettle();
      await visit.be('Omar');
      await visit.openThing(thing);
      await visit.say(texts.buyAsk);
      expect(find.byType(TalkPage), findsOneWidget);
      expect(
        find.text(texts.demoGoOnAs('\u2068Nadia Selim\u2069')),
        findsOneWidget,
      );
      await visit.end();
    });
  }

  testWidgets('a problem is decided, and the money goes back', (tester) async {
    final visit = await _Visit.begin(tester);
    final texts = visit.texts;
    await _buyTheMirror(visit);
    await visit.goOnAs('Nadia Selim');
    await visit.say(texts.orderSent);
    await visit.goOnAs('Omar Haddad');
    await visit.say(texts.troubleStart);
    await visit.say(texts.reasonFake);
    await tester.enterText(find.byType(TextField).first, 'It is plastic');
    await visit.press(find.byType(FilledButton));
    expect(find.text(texts.demoDecideHelp), findsOneWidget);
    final before = visit.demo.market.ledger.balance(Ledger.outside);
    await visit.say(texts.demoDecideBuyer);
    expect(find.text(texts.decidedAll), findsOneWidget);
    expect(find.text(texts.demoDecideHelp), findsNothing);
    expect(
      visit.demo.market.ledger.balance(Ledger.outside),
      greaterThan(before),
    );
    await visit.end();
  });

  testWidgets('five days without sending give the money back', (tester) async {
    final visit = await _Visit.begin(tester);
    final texts = visit.texts;
    await _buyTheMirror(visit);
    for (var day = 0; day < 5; day++) {
      expect(find.text(texts.orderCancel), findsNothing);
      await visit.say(texts.demoDayLater);
    }
    expect(find.text(texts.demoDayLater), findsNothing);
    expect(visit.demo.market.ledger.transfers.last.kind, 'refund');
    await visit.end();
  });

  for (final language in const <String>['en', 'ar']) {
    testWidgets('a phone that cannot save says so ($language)', (tester) async {
      final phone = _FullPhone();
      final visit = await _Visit.begin(
        tester,
        language: language,
        size: const Size(320, 640),
        letters: 2,
        journal: phone,
      );
      final words = find.text(visit.texts.demoNotSaved);
      expect(words, findsNothing);
      phone.isFull = true;
      await visit.be('Omar');
      expect(words, findsOneWidget);
      expect(tester.takeException(), isNull);
      phone.isFull = false;
      await visit.be('Omar');
      expect(words, findsNothing);
      await visit.end();
    });
  }

  testWidgets('closed and opened again, everything is still there', (
    tester,
  ) async {
    final first = await _Visit.begin(tester);
    await _buyTheMirror(first);
    await first.end();
    await first.demo.market.written;
    final again = await _Visit.begin(
      tester,
      journal: first.journal,
      tokens: first.tokens,
    );
    expect(
      again.demo.market.ledger.balances,
      first.demo.market.ledger.balances,
    );
    await again.say(again.texts.navMine);
    expect(find.text('Omar Haddad'), findsWidgets);
    await again.end();
  });

  testWidgets('begun again, nobody is signed in and the thing is back', (
    tester,
  ) async {
    final visit = await _Visit.begin(tester);
    final texts = visit.texts;
    await _buyTheMirror(visit);
    await visit.back();
    await tester.pumpAndSettle();
    while (find.byType(StartPage).hitTestable().evaluate().isEmpty) {
      await visit.back();
      await tester.pumpAndSettle();
    }
    await visit.say(texts.demoOpen);
    await tester.scrollUntilVisible(
      find.text(texts.demoAgainYes),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await visit.say(texts.demoAgainYes);
    // Asked first. The button of the question is on top.
    await tester.tap(find.text(texts.demoAgainYes).last);
    await tester.pumpAndSettle();
    expect(find.byType(DemoPage), findsNothing);
    expect(await visit.tokens.read(), isNull);
    await visit.say(texts.navMine);
    expect(find.text(texts.signInPromptMine), findsOneWidget);
    await visit.say(texts.navLookAround);
    await visit.openThing(thing);
    await visit.end();
  });

  testWidgets('a demo that is new forgets the old session', (tester) async {
    final visit = await _Visit.begin(
      tester,
      tokens: MemoryTokenStore('of an earlier demo'),
    );
    expect(await visit.tokens.read(), isNull);
    expect(find.text(visit.texts.fieldPassword), findsNothing);
    expect(find.byType(StartPage), findsOneWidget);
    await visit.end();
  });

  testWidgets('a wide window shows it as wide as a phone, in the middle', (
    tester,
  ) async {
    final visit = await _Visit.begin(tester, size: const Size(1440, 900));
    final page = tester.getRect(find.byType(StartPage));
    expect(page.width, 560);
    expect(page.center.dx, 720);
    await visit.say(visit.texts.demoOpen);
    expect(tester.getRect(find.byType(DemoPage)).width, 560);
    await visit.end();
  });

  testWidgets('no text on the screen has spread letters', (tester) async {
    // Material spreads small letters. That tears Arabic words apart.
    var read = 0;
    final visit = await _Visit.begin(tester, language: 'ar');
    void check() {
      final onStamps = tester
          .widgetList<RichText>(
            find.descendant(
              of: find.byType(OwnerStamp),
              matching: find.byType(RichText),
            ),
          )
          .toSet();
      for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
        if (onStamps.contains(text)) {
          continue;
        }
        text.text.visitChildren((InlineSpan span) {
          final words = span is TextSpan ? span.text ?? '' : '';
          if (words.isNotEmpty) {
            read++;
            expect(span.style?.letterSpacing ?? 0, 0, reason: words);
          }
          return true;
        });
      }
    }

    check();
    await visit.say(visit.texts.demoOpen);
    check();
    await visit.press(find.textContaining('Omar'));
    await visit.openThing(thing);
    check();
    await visit.say(visit.texts.buyAsk);
    check();
    expect(read, greaterThan(60));
    await visit.end();
    // A stamp may spread its letters, but only those that are not joined.
    expect(spreadOf('SOLD', 1.4), 1.4);
    expect(spreadOf('مباع', 1.4), 0);
  });

  testWidgets('language and dark are on top of the first page', (tester) async {
    final visit = await _Visit.begin(tester);
    final start = tester.element(find.byType(StartPage));
    expect(Theme.of(start).brightness, Brightness.light);
    final english = visit.texts;
    Finder onTop(String words) => find.descendant(
      of: find.byType(TopChoices),
      matching: find.text(words),
    );
    await visit.press(
      find.byTooltip('${english.themeHeading}: ${english.themeDark}'),
    );
    expect(Theme.of(start).brightness, Brightness.dark);
    await visit.press(onTop(english.languageArabic));
    expect(Directionality.of(start), TextDirection.rtl);
    await visit.press(onTop('English'));
    expect(Directionality.of(start), TextDirection.ltr);
    await visit.end();
  });

  testWidgets('another address in the browser changes nothing', (tester) async {
    final visit = await _Visit.begin(tester);
    await tester.binding.handlePushRoute('/somewhere/else');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(StartPage), findsOneWidget);
    await visit.end();
  });

  testWidgets('the demo pages can be used by everybody', (tester) async {
    final handle = tester.ensureSemantics();
    for (final mode in const <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      final visit = await _Visit.begin(
        tester,
        size: const Size(412, 6000),
        mode: mode,
      );
      Future<void> check() async {
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        // The check reads pixels, and small thin letters are nearly all blurred
        // edge: Linux and Windows blur them differently. Letters of twice the
        // size show their color, and the limit stays the 4.5 of small text.
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        await tester.pumpAndSettle();
        // Text outside of the window would be skipped without a word.
        for (final state in tester.stateList<ScrollableState>(
          find.byType(Scrollable).hitTestable(),
        )) {
          if (state.position.axis == Axis.vertical) {
            expect(state.position.maxScrollExtent, 0, reason: 'window too low');
          }
        }
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        tester.platformDispatcher.textScaleFactorTestValue = 1;
        await tester.pumpAndSettle();
      }

      await visit.say(visit.texts.demoOpen);
      await check();
      await visit.back();
      await tester.pumpAndSettle();
      await visit.be('Omar');
      await visit.openThing(thing);
      await visit.say(visit.texts.buyAsk);
      await check();
      await visit.end();
    }
    handle.dispose();
  });

  group('the journal in a file', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('demo_journal'));
    tearDown(() => folder.deleteSync(recursive: true));
    FileJournal open() => FileJournal(folder: () async => folder);

    test('keeps lines in order, also strange ones', () async {
      final journal = open();
      expect(await journal.read(), isEmpty);
      await journal.add('one');
      await journal.add('{"body":"سلام \\n 🙂"}');
      expect(await open().read(), <String>['one', '{"body":"سلام \\n 🙂"}']);
      await journal.begin('new');
      await journal.add('two');
      expect(await open().read(), <String>['new', 'two']);
    });

    test('half a line of a full disk is gone before the next try', () async {
      final journal = open();
      await journal.begin('head');
      await journal.add('one');
      final file = File('${folder.path}/demo_journal.txt');
      // This is what a write leaves behind when the space ends in its middle.
      file.writeAsStringSync('{"at":17', mode: FileMode.append);
      await journal.add('two');
      await journal.add('three');
      expect(await open().read(), <String>['head', 'one', 'two', 'three']);
    });

    test('the old lines stay until the new beginning is written', () async {
      final journal = open();
      await journal.begin('head');
      await journal.add('one');
      // Something is in the way of the new file.
      final wall = Directory('${folder.path}/demo_journal.txt.new')
        ..createSync();
      await expectLater(
        journal.begin('fresh'),
        throwsA(isA<FileSystemException>()),
      );
      expect(await open().read(), <String>['head', 'one']);
      wall.deleteSync();
      await journal.begin('fresh');
      expect(await open().read(), <String>['fresh']);
    });

    test('a torn last line does not swallow the next one', () async {
      await open().add('one');
      File(
        '${folder.path}/demo_journal.txt',
      ).writeAsBytesSync(<int>[0x7B, 0xD8], mode: FileMode.append);
      final journal = open();
      await journal.read();
      await journal.add('three');
      final lines = await open().read();
      expect(lines, hasLength(3));
      expect(lines.first, 'one');
      expect(lines.last, 'three');
    });
  });
}
