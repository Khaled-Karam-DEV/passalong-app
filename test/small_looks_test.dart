import 'dart:async';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:passalong/data/choices.dart';
import 'package:passalong/data/deals.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/demo/demo_page.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/l10n/made/texts_ar.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/mine_page.dart';
import 'package:passalong/pages/news_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/pages/reason_page.dart';
import 'package:passalong/pages/saved_page.dart';
import 'package:passalong/pages/search_page.dart';
import 'package:passalong/pages/sign_in_page.dart';
import 'package:passalong/pages/talk_page.dart';
import 'package:passalong/pages/wallet_page.dart';
import 'package:passalong/parts/category_details_fields.dart';
import 'package:passalong/parts/choice_box.dart';
import 'package:passalong/parts/item_gallery.dart';
import 'package:passalong/parts/look.dart';
import 'package:passalong/parts/my_item_row.dart';
import 'package:passalong/parts/small.dart';
import 'package:passalong/parts/stamp.dart';
import 'package:passalong/parts/status_rows.dart';

import 'deal_fixtures.dart';
import 'deal_pages_test.dart' show app, press, useTallWindow;
import 'test_fixtures.dart';
import 'visit.dart';
import 'walk.dart' show Walk, chair;

const Locale _arabic = Locale('ar');

/// How much of the icon its number hides.
Future<double> _hidden(
  WidgetTester tester,
  double letters,
  TextDirection direction,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: lightTheme(),
      home: Directionality(
        textDirection: direction,
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(letters)),
          child: const Center(
            child: CountIcon(icon: Icons.person, count: 3, spoken: '3 new'),
          ),
        ),
      ),
    ),
  );
  final icon = tester.getRect(find.byIcon(Icons.person));
  final number = tester.getRect(
    find.ancestor(of: find.text('3'), matching: find.byType(Container)).first,
  );
  final both = icon.intersect(number);
  expect(both.width, greaterThan(0), reason: 'it sits on a corner');
  return both.width * both.height / (icon.width * icon.height);
}

/// The bar below with its four places, each with [count] on it.
Widget _fourPlaces(int count, double letters, TextDirection direction) =>
    MaterialApp(
      theme: lightTheme(),
      home: Builder(
        builder: (context) => Directionality(
          textDirection: direction,
          child: MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(letters)),
            child: Row(
              children: <Widget>[
                for (var i = 0; i < 4; i++)
                  Expanded(
                    child: Center(
                      child: CountIcon(
                        key: ValueKey<int>(i),
                        icon: Icons.person,
                        count: count,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

Future<Deals> _deals(WidgetTester tester, FakeServer server) async {
  useTallWindow(tester);
  final deals = await makeDeals(server);
  addTearDown(() => endDeals(deals));
  return deals;
}

/// What stands under a heading of the order page, by its texts.
Future<void> _openOrder(WidgetTester tester, Json order) async {
  final server = FakeServer();
  server.answers['GET /api/orders/$orderId'] = (_) => jsonOk(order);
  final deals = await _deals(tester, server);
  await tester.pumpWidget(
    app(deals, OrderPage(deals: deals, orderId: orderId)),
  );
  await tester.pumpAndSettle();
}

Future<void> _openMine(WidgetTester tester, Deals deals) => tester.pumpWidget(
  app(
    deals,
    Scaffold(
      body: MinePage(
        deals: deals,
        shop: deals.shop,
        session: deals.shop.session,
        choices: Choices(),
        photoPicker: FakePhotoPicker(),
      ),
    ),
  ),
);

/// The page to put something up, with a server that refuses with [refusal].
Future<void> _putUpEmpty(WidgetTester tester, http.Response refusal) async {
  final server = FakeServer();
  final draft = sampleItemMap(state: 'draft', mine: true);
  server.answers['POST /api/items'] = (_) => jsonOk(draft, status: 201);
  server.answers['POST /api/items/$itemId/publish'] = (_) => refusal;
  final deals = await _deals(tester, server);
  await tester.pumpWidget(
    app(deals, PutUpPage(shop: deals.shop, photoPicker: FakePhotoPicker())),
  );
  await tester.pumpAndSettle();
  await press(tester, find.widgetWithText(FilledButton, 'Put it up'));
  expect(server.askedFor('POST', '/api/items/$itemId/publish'), hasLength(1));
}

/// Refuses the list of people as long as it says so.
class _NoPeople extends http.BaseClient {
  _NoPeople(this._shop);

  final http.Client _shop;
  bool refuses = true;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      refuses && request.url.path == '/api/demo/people'
      ? throw http.ClientException('No signal', request.url)
      : _shop.send(request);
}

/// "Your things" with what [answer] says, which a test can change later.
Future<Deals> _mine(
  WidgetTester tester,
  http.Response Function() answer,
) async {
  final server = FakeServer();
  server.answers['GET /api/me/items'] = (_) => answer();
  final deals = await _deals(tester, server);
  await _openMine(tester, deals);
  await tester.pumpAndSettle();
  return deals;
}

http.Response _things(List<(String, String)> all) => jsonOk(<String, Object?>{
  'items': <Object?>[
    for (final (index, (title, state)) in all.indexed)
      sampleItemMap(
        id: messageId(index),
        title: title,
        state: state,
        mine: true,
      ),
  ],
});

void main() {
  for (final language in const <String>['en', 'ar']) {
    testWidgets('large numbers stay inside the bar below ($language)', (
      tester,
    ) async {
      final visit = await Visit.begin(
        tester,
        language: language,
        size: const Size(320, 640),
        letters: 2,
      );
      final walk = Walk(visit)
        ..talk()
        ..order(chair, 'done');
      expect(walk.unread('seller'), greaterThan(0));
      await visit.say(visit.texts.demoOpen);
      await visit.scrollTo(find.textContaining('Nadia'));
      final icons = find.byWidgetPredicate(
        (one) => one is CountIcon && one.count > 0,
      );
      expect(icons, findsWidgets);
      final bar = tester.getRect(
        find
            .ancestor(
              of: find.byType(CountIcon).first,
              matching: find.byType(Row),
            )
            .first,
      );
      for (final icon in icons.evaluate()) {
        final number = tester.getRect(
          find
              .ancestor(
                of: find.descendant(
                  of: find.byWidget(icon.widget),
                  matching: find.byType(Text),
                ),
                matching: find.byType(Container),
              )
              .first,
        );
        expect(bar.contains(number.topLeft), isTrue);
        expect(bar.contains(number.bottomRight), isTrue);
      }
      await visit.end();
    });
  }
  for (final direction in TextDirection.values) {
    testWidgets('a number hides no more of its icon with large letters '
        '(${direction.name})', (tester) async {
      final normal = await _hidden(tester, 1, direction);
      for (final letters in const <double>[1.3, 2, 3.2]) {
        expect(
          await _hidden(tester, letters, direction),
          lessThan(normal),
          reason: 'letters $letters times as large',
        );
      }
    });
  }

  for (final direction in TextDirection.values) {
    for (final width in const <double>[320, 360]) {
      testWidgets('a number of two or three digits is not cut at the edge '
          '(${direction.name}, $width wide)', (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(width, 640);
        addTearDown(tester.view.reset);
        var normal = 0.0;
        for (final letters in const <double>[1, 1.3, 2, 3.2]) {
          for (final count in const <int>[3, 12, 88, 120]) {
            await tester.pumpWidget(_fourPlaces(count, letters, direction));
            for (final place in find.byType(CountIcon).evaluate()) {
              final words = find.descendant(
                of: find.byWidget(place.widget),
                matching: find.byType(Text),
              );
              final number = tester.getRect(
                find
                    .ancestor(of: words, matching: find.byType(Container))
                    .first,
              );
              final reason = '$count, letters $letters times as large';
              expect(number.left, greaterThanOrEqualTo(0), reason: reason);
              expect(number.right, lessThanOrEqualTo(width), reason: reason);
              // And it is not made smaller than for anybody else.
              final text = tester.getRect(words);
              if (letters == 1) {
                normal = text.height;
              }
              expect(text.height, greaterThanOrEqualTo(normal), reason: reason);
              expect(number.contains(text.centerLeft), isTrue, reason: reason);
              expect(number.right, greaterThan(text.right), reason: reason);
            }
          }
        }
      });
    }
  }

  testWidgets('the news say that the thing was sent, not refused', (
    tester,
  ) async {
    final server = FakeServer();
    server.answers['GET /api/me/news'] = (_) => jsonOk(<String, Object?>{
      'news': <Object?>[
        <String, Object?>{
          'id': messageId(9),
          'kind': 'order_sent',
          'at': '2026-01-20T10:00:00Z',
          'seen': true,
          'item': itemShort(),
          'orderId': orderId,
        },
      ],
    });
    final deals = await _deals(tester, server);
    await tester.pumpWidget(app(deals, NewsPage(deals: deals)));
    await tester.pumpAndSettle();
    expect(find.textContaining('sent or handed over'), findsOneWidget);
    expect(find.textContaining('passed on'), findsNothing);
  });

  for (final (name, path, page) in <(String, String, Widget Function(Deals))>[
    (
      'a thing',
      'GET /api/items/$itemId',
      (Deals d) => ItemPage(
        itemId: itemId,
        shop: d.shop,
        photoPicker: FakePhotoPicker(),
      ),
    ),
    (
      'a talk',
      'GET /api/talks/$talkId',
      (Deals d) => TalkPage(deals: d, talkId: talkId),
    ),
  ]) {
    testWidgets('"Loading" begins on the right in Arabic: $name', (
      tester,
    ) async {
      final server = FakeServer();
      final wait = Completer<http.Response>();
      server.answers[path] = (_) => wait.future;
      final deals = await _deals(tester, server);
      await tester.pumpWidget(app(deals, page(deals), locale: _arabic));
      await tester.pump();
      final loading = find.text(TextsAr().loading);
      expect(tester.getTopRight(loading).dx, 412 - 16);
      wait.complete(jsonProblem(404, 'not_found'));
      await tester.pumpAndSettle();
    });
  }

  group('Arabic with other words in it', () {
    final texts = TextsAr();

    test('a price keeps its sign in front', () {
      expect(texts.postageAmount(r'$9'), contains('\u2068\$9\u2069'));
    });

    test('two is said once', () {
      for (final line in <String>[
        texts.photoCount(2),
        texts.itemCount(2),
        texts.problemTooMany(2),
        texts.reviewsAverage(2, '5'),
      ]) {
        expect(line, isNot(contains('2')));
      }
      // This one names a button with a 2 on it, so it must say the same 2.
      expect(texts.filtersActive(2), contains('2'));
      expect(texts.photoCount(3), contains('3'));
      expect(texts.itemCount(3), contains('3'));
    });

    testWidgets('the name stands before the town on the sign-in page', (
      tester,
    ) async {
      final server = FakeServer();
      server.answers['GET /api/demo/people'] = (_) =>
          jsonOk(sampleDemoPeopleMap());
      final deals = await _deals(tester, server);
      final shop = deals.shop;
      await tester.pumpWidget(
        app(
          deals,
          SignInPage(session: shop.session, shop: shop),
          locale: _arabic,
        ),
      );
      await tester.pumpAndSettle();
      final line = find.textContaining('Leeds');
      final text = tester.renderObject<RenderParagraph>(
        find.descendant(of: line, matching: find.byType(RichText)),
      );
      final words = text.text.toPlainText();
      double leftOf(String word) => text
          .getBoxesForSelection(
            TextSelection(
              baseOffset: words.indexOf(word),
              extentOffset: words.indexOf(word) + word.length,
            ),
          )
          .first
          .left;
      expect(leftOf('Sam'), greaterThan(leftOf('Leeds')));
    });

    testWidgets('what a person writes keeps its own direction', (tester) async {
      final deals = await _deals(tester, FakeServer());
      await tester.pumpWidget(
        app(
          deals,
          PutUpPage(
            shop: deals.shop,
            photoPicker: FakePhotoPicker(),
            editingItem: Item.fromJson(sampleItemMap(mine: true)),
          ),
          locale: _arabic,
        ),
      );
      await tester.pumpAndSettle();
      final field = find.widgetWithText(
        TextField,
        'Clean inside, whistles well.',
      );
      EditableText inside() => tester.widget<EditableText>(
        find.descendant(
          of: find.widgetWithText(TextField, texts.fieldDescription),
          matching: find.byType(EditableText),
        ),
      );
      expect(inside().textDirection, TextDirection.ltr);
      expect(inside().textAlign, TextAlign.right);
      await tester.enterText(field, 'نظيف من الداخل.');
      await tester.pump();
      expect(inside().textDirection, TextDirection.rtl);
      expect(inside().textAlign, TextAlign.right);
      await tester.pump(const Duration(seconds: 1));
    });
  });

  for (final (name, page) in <(String, Widget Function(Deals))>[
    ('a message', (Deals d) => TalkPage(deals: d, talkId: talkId)),
    ('a review', (Deals d) => OrderPage(deals: d, orderId: orderId)),
    (
      'a reason',
      (Deals d) => ReasonPage(
        title: 'title',
        question: 'question',
        reasons: const <String, String>{'a': 'a'},
        wordsLabel: 'words',
        wordsNeeded: false,
        onSend: (_, _, _) async {},
      ),
    ),
  ]) {
    testWidgets('$name in English stays whole on an Arabic page', (
      tester,
    ) async {
      final server = FakeServer();
      server.answers['GET /api/orders/$orderId'] = (_) =>
          jsonOk(orderJson(state: 'done'));
      server.answers['GET /api/orders/$orderId/trust'] = (_) =>
          jsonOk(trustJson(canReview: true));
      final deals = await _deals(tester, server);
      await tester.pumpWidget(app(deals, page(deals), locale: _arabic));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      await tester.enterText(field, 'It whistles well.');
      await tester.pump();
      final inside = tester.widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      );
      expect(inside.textDirection, TextDirection.ltr);
      expect(inside.textAlign, TextAlign.right);
    });
  }

  testWidgets('"Your things" counts only what it knows', (tester) async {
    final server = FakeServer();
    var answer = Completer<http.Response>();
    server.answers['GET /api/me/items'] = (_) => answer.future;
    final deals = await _deals(tester, server);
    await _openMine(tester, deals);
    await tester.pump();
    expect(find.text('Loading'), findsOneWidget);
    expect(find.text('0 things'), findsNothing);
    expect(find.text('Live'), findsOneWidget);

    answer.complete(jsonProblem(500, 'broken'));
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('0 things'), findsNothing);
    expect(find.text('Live'), findsOneWidget);

    answer = Completer<http.Response>()
      ..complete(jsonOk(<String, Object?>{'items': <Object?>[]}));
    await press(tester, find.text('Try again'));
    expect(find.text('0 things'), findsOneWidget);
    expect(find.text('Live (0)'), findsOneWidget);
  });

  testWidgets('the things of the person before are gone at once', (
    tester,
  ) async {
    final server = FakeServer();
    server.answers['GET /api/me/items'] = (_) => jsonOk(<String, Object?>{
      'items': <Object?>[sampleItemMap(mine: true)],
    });
    server.answers['POST /api/demo/sessions'] = (_) => jsonOk(<String, Object?>{
      'token': 'tok-456',
      'member': sampleMeMap(id: messageId(7), name: 'Omar'),
    }, status: 201);
    final deals = await _deals(tester, server);
    await _openMine(tester, deals);
    await tester.pumpAndSettle();
    expect(find.text('Brass kettle'), findsOneWidget);
    expect(find.text('Live (1)'), findsOneWidget);

    final wait = Completer<http.Response>();
    server.answers['GET /api/me/items'] = (_) => wait.future;
    await deals.shop.session.demoSignIn(DemoPersonKind.buyer);
    await tester.pump();
    expect(find.text('Omar'), findsWidgets);
    expect(find.text('Brass kettle'), findsNothing);
    expect(find.text('Live'), findsOneWidget);
    wait.complete(jsonOk(<String, Object?>{'items': <Object?>[]}));
    await tester.pumpAndSettle();
  });

  testWidgets('"Your things" says when it could not load again', (
    tester,
  ) async {
    var answer = _things(const <(String, String)>[('Brass kettle', 'live')]);
    final deals = await _mine(tester, () => answer);
    expect(find.text('Try again'), findsNothing);

    answer = jsonProblem(503, 'unavailable');
    deals.shop.itemsMayHaveChanged();
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Brass kettle'), findsOneWidget);
    expect(find.text('Live (1)'), findsOneWidget);

    answer = _things(const <(String, String)>[('Blue kettle', 'live')]);
    await press(tester, find.text('Try again'));
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Blue kettle'), findsOneWidget);
  });

  testWidgets('a hidden thing can be found among "Your things"', (
    tester,
  ) async {
    var answer = _things(const <(String, String)>[
      ('Brass kettle', 'live'),
      ('Odd knife', 'hidden'),
    ]);
    final deals = await _mine(tester, () => answer);
    expect(find.text('2 things'), findsOneWidget);
    expect(find.text('Live (1)'), findsOneWidget);
    await press(tester, find.text('Hidden (1)'));
    expect(find.text('Odd knife'), findsOneWidget);
    expect(find.text('Brass kettle'), findsNothing);

    // It is not hidden any more, so its tab goes, and nobody stands in it.
    answer = _things(const <(String, String)>[
      ('Brass kettle', 'live'),
      ('Odd knife', 'draft'),
    ]);
    deals.shop.itemsMayHaveChanged();
    await tester.pumpAndSettle();
    expect(find.textContaining('Hidden'), findsNothing);
    expect(find.text('Brass kettle'), findsOneWidget);
  });

  testWidgets('of 200 things only those in sight are built', (tester) async {
    await _mine(
      tester,
      () => _things(<(String, String)>[
        for (var i = 0; i < 200; i++) ('Kettle $i', 'live'),
      ]),
    );
    expect(find.text('Live (200)'), findsOneWidget);
    expect(
      find.byType(MyItemRow, skipOffstage: false).evaluate().length,
      inInclusiveRange(5, 40),
    );
  });

  for (final letters in <double>[1, 2]) {
    testWidgets('no label touches the box above it, letters x$letters', (
      tester,
    ) async {
      final visit = await Visit.begin(
        tester,
        size: const Size(400, 3000),
        letters: letters,
      );
      await visit.be('Nadia');
      await visit.openThing('Mustard armchair, 1960s');
      await visit.say(visit.texts.changeItem);
      double bottomOf(Finder box) => tester.getRect(box.last).bottom;
      Finder field(String label) => find.ancestor(
        of: find.text(label),
        matching: find.byType(InputDecorator),
      );
      for (final (label, above) in <(String, Finder)>[
        ('Material', find.byType(ChoiceBox)),
        ('Width in cm', field('Material')),
        ('Price (USD)', field('Width in cm')),
        ('Description', field('Postage (USD)')),
      ]) {
        expect(
          tester.getRect(find.text(label)).top - bottomOf(above),
          greaterThanOrEqualTo(8),
          reason: label,
        );
      }
      await visit.end();
    });
  }

  for (final letters in <double>[1, 2]) {
    testWidgets('nor in the other forms, letters x$letters', (tester) async {
      final visit = await Visit.begin(
        tester,
        size: const Size(400, 3000),
        letters: letters,
      );
      final texts = visit.texts;
      Finder field(String label) => find.ancestor(
        of: find.text(label),
        matching: find.byType(InputDecorator),
      );
      Future<void> look(List<String> labels) async {
        await tester.pumpAndSettle();
        for (var i = 1; i < labels.length; i++) {
          expect(
            tester.getRect(find.text(labels[i])).top -
                tester.getRect(field(labels[i - 1]).last).bottom,
            greaterThanOrEqualTo(8),
            reason: labels[i],
          );
        }
      }

      void under(String heading, String label) => expect(
        tester.getRect(find.text(label)).top -
            tester.getRect(find.text(heading).last).bottom,
        greaterThanOrEqualTo(8),
        reason: '$label under $heading',
      );

      await visit.say(texts.navMine);
      await visit.say(texts.join);
      final joining = <String>[
        texts.fieldName,
        texts.fieldTown,
        texts.fieldEmail,
        texts.fieldPassword,
      ];
      for (final label in joining) {
        await tester.enterText(field(label), 'x');
      }
      await look(joining);
      await visit.back();

      await visit.be('Omar');
      await visit.say(texts.navMine);
      await look(<String>[texts.fieldName, texts.fieldTown]);
      under(texts.settingsHeading, texts.fieldName);

      await visit.say(texts.navLookAround);
      await visit.openThing('Round rattan mirror');
      await visit.press(
        find.textContaining(texts.buyBuy('#').split('#').first),
      );
      await visit.say(texts.payFill);
      await look(<String>[
        texts.payName,
        texts.payStreet,
        texts.payTown,
        texts.payPostcode,
        texts.payCountry,
      ]);
      under(texts.payAddressHeading, texts.payName);
      await visit.end();
    });
  }

  testWidgets('nor in the wallet', (tester) async {
    final deals = await _deals(tester, FakeServer());
    await tester.pumpWidget(app(deals, WalletPage(deals: deals)));
    await tester.pumpAndSettle();
    final amount = find.byType(TextField);
    await tester.enterText(amount, '5');
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.text('How much')).top -
          tester
              .getRect(
                find.text('Demo. It is written down, but no money moves'),
              )
              .bottom,
      greaterThanOrEqualTo(8),
    );
  });

  testWidgets('the offline box does not touch the photo', (tester) async {
    final server = FakeServer();
    final deals = await _deals(tester, server);
    await deals.shop.getItem(itemId);
    server.offline = true;
    await tester.pumpWidget(
      app(
        deals,
        ItemPage(
          itemId: itemId,
          shop: deals.shop,
          photoPicker: FakePhotoPicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byType(ItemGallery)).top -
          tester.getRect(find.byType(OfflineBar)).bottom,
      greaterThanOrEqualTo(12),
    );
  });

  testWidgets('the demo page can ask again for its people', (tester) async {
    late final _NoPeople line;
    final visit = await Visit.begin(
      tester,
      through: (http.Client shop) => line = _NoPeople(shop),
    );
    await visit.say(visit.texts.demoOpen);
    expect(find.textContaining('Omar'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    line.refuses = false;
    await visit.say('Try again');
    expect(find.text('Try again'), findsNothing);
    await visit.press(find.textContaining('Omar'));
    expect(find.byType(DemoPage), findsNothing);
    await visit.end();
  });

  for (final language in const <String>['en', 'ar']) {
    testWidgets('a saved thing that is sold says so, and can go ($language)', (
      tester,
    ) async {
      final visit = await Visit.begin(tester, language: language);
      final texts = visit.texts;
      final walk = Walk(visit);
      walk.saves('buyer', walk.thingCalled(chair));
      walk.saves('buyer', walk.thingCalled(thing));
      walk.order(chair, 'done');
      await visit.be('Omar');
      await visit.say(texts.navMine);
      await visit.say(texts.savedTitle);
      final sold = find.descendant(
        of: find.byType(SavedPage),
        matching: find.byType(WordStamp),
      );
      // Only the chair is sold, the mirror is not.
      expect(find.text(thing), findsOneWidget);
      expect(tester.widget<WordStamp>(sold).text, texts.stateSold);
      await visit.press(find.text(chair));
      expect(find.text(texts.savedHelp), findsNothing);
      await visit.say(texts.savedSave);
      await visit.back();
      expect(find.text(chair), findsNothing);
      expect(find.text(thing), findsOneWidget);
      await visit.end();
    });
  }

  testWidgets('a sold thing has "Save" only for who saved it', (tester) async {
    for (final (state, saved, buttons) in const <(String, bool, int)>[
      ('live', false, 1),
      ('reserved', false, 1),
      ('sold', false, 0),
      ('sold', true, 1),
    ]) {
      final server = FakeServer();
      server.answers['GET /api/items/$itemId'] = (_) => jsonOk(
        <String, Object?>{...sampleItemMap(state: state), 'saved': saved},
      );
      final deals = await _deals(tester, server);
      await tester.pumpWidget(
        app(
          deals,
          ItemPage(
            key: UniqueKey(),
            itemId: itemId,
            shop: deals.shop,
            photoPicker: FakePhotoPicker(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Brass kettle'), findsWidgets, reason: state);
      expect(find.text('Save'), findsNWidgets(buttons), reason: state);
    }
  });

  testWidgets('a loading error is said by itself', (tester) async {
    final deals = await _deals(tester, FakeServer());
    for (final row in <Widget>[
      RetryRow(message: 'Something went wrong', onRetry: () {}),
      OfflineBar(savedAt: DateTime.now(), onRetry: () {}),
    ]) {
      await tester.pumpWidget(app(deals, Scaffold(body: row)));
      final words = find.descendant(
        of: find.byWidget(row),
        matching: find.byWidgetPredicate(
          (Widget one) => one is Text && one.data != 'Try again',
        ),
      );
      expect(
        tester.getSemantics(words),
        isSemantics(isLiveRegion: true, isButton: false),
        reason: '$row',
      );
      expect(
        tester.getSemantics(find.text('Try again')),
        isSemantics(isLiveRegion: false, isButton: true),
        reason: '$row',
      );
    }
  });

  testWidgets('a refused empty form does not say "Saved"', (tester) async {
    await _putUpEmpty(
      tester,
      jsonProblem(
        400,
        'invalid',
        fields: <String, String>{'title': 'missing', 'price': 'missing'},
      ),
    );
    expect(find.text('Needed'), findsNWidgets(2));
    expect(find.text('Saved'), findsNothing);
  });

  testWidgets('a draft that is safe still says so when the net is gone', (
    tester,
  ) async {
    await _putUpEmpty(tester, jsonProblem(503, 'busy'));
    expect(find.text('Saved'), findsOneWidget);
  });

  group('the address on an order', () {
    Json without(Json order, String key) =>
        <String, Object?>{...order}..remove(key);

    for (final (name, order, heading) in <(String, Json, String)>[
      ('to send', orderJson(state: 'held', side: 'selling'), 'Send it to'),
      (
        'sent, seller',
        orderJson(state: 'sent', side: 'selling'),
        'The address',
      ),
      ('sent, buyer', orderJson(state: 'sent'), 'It goes to'),
      ('done, buyer', orderJson(state: 'done'), 'The address'),
      (
        'done, seller',
        without(orderJson(state: 'done', side: 'selling'), 'address'),
        'The parcel',
      ),
    ]) {
      testWidgets(name, (tester) async {
        await _openOrder(tester, order);
        const all = <String>[
          'Send it to',
          'It goes to',
          'The address',
          'The parcel',
        ];
        expect(
          <String>[
            for (final one in all)
              if (find.text(one).evaluate().isNotEmpty) one,
          ],
          <String>[heading],
        );
      });
    }
  });

  testWidgets('a short detail does not count its letters', (tester) async {
    const category = Category(
      slug: 'home',
      names: Names(en: 'Home', ar: 'البيت'),
      details: <CategoryDetail>[
        CategoryDetail(
          key: 'material',
          names: Names(en: 'Material', ar: 'الخامة'),
          kind: DetailKind.text,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme(),
        localizationsDelegates: Texts.localizationsDelegates,
        supportedLocales: Texts.supportedLocales,
        home: Scaffold(
          body: CategoryDetailsFields(
            category: category,
            values: const <String, String>{},
            fieldErrors: const <String, String>{},
            onChanged: (_, _) {},
          ),
        ),
      ),
    );
    expect(find.text('Material'), findsOneWidget);
    expect(find.textContaining('/100'), findsNothing);
  });

  testWidgets('the search says what to do, before and after', (tester) async {
    final server = FakeServer();
    server.answers['GET /api/items'] = (_) =>
        jsonOk(<String, Object?>{'items': <Object?>[], 'similar': false});
    final deals = await _deals(tester, server);
    await tester.pumpWidget(
      app(deals, SearchPage(shop: deals.shop, photoPicker: FakePhotoPicker())),
    );
    final begin = find.text('Write what you look for, like "lamp" or "chair"');
    final tip = find.text('Try another word, or fewer words');
    expect(begin, findsOneWidget);
    expect(tip, findsNothing);

    await tester.enterText(find.byType(TextField), 'zebra');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('Nothing found'), findsOneWidget);
    expect(begin, findsNothing);
    expect(tip, findsOneWidget);
  });

  testWidgets('the offline line writes the time like every other page', (
    tester,
  ) async {
    final deals = await _deals(tester, FakeServer());
    final now = DateTime.now();
    Future<void> show(DateTime at) =>
        tester.pumpWidget(app(deals, Scaffold(body: OfflineBar(savedAt: at))));
    await show(DateTime(now.year, now.month, now.day, 19, 50));
    expect(find.textContaining('7:50'), findsOneWidget);
    expect(find.textContaining('19:50'), findsNothing);
    await show(DateTime(2025, 1, 3, 19, 50));
    expect(find.textContaining('Jan 3'), findsOneWidget);
  });
}
