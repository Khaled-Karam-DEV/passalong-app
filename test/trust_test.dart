import 'dart:convert';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:passalong/data/deals.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/trusts.dart';
import 'package:passalong/data/waiting_message.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/reason_page.dart';
import 'package:passalong/pages/reviews_page.dart';
import 'package:passalong/parts/close_account.dart';
import 'package:passalong/parts/order_trust.dart';

import 'deal_fixtures.dart';
import 'deal_pages_test.dart' show app, press, useTallWindow;
import 'test_fixtures.dart';

const String orderPath = '/api/orders/$orderId';

/// An order in this state, with this around it.
FakeServer serverWith({
  required String state,
  required Json trust,
  List<String> can = const <String>[],
}) => FakeServer()
  ..answers['GET $orderPath'] = ((_) =>
      jsonOk(orderJson(state: state, version: 3, can: can)))
  ..answers['GET $orderPath/trust'] = ((_) => jsonOk(trust))
  ..answers['GET /api/members/${person('Nadia')['id']}/reviews'] = ((_) =>
      jsonOk(<String, Object?>{
        'count': 2,
        'average': 45,
        'reviews': <Object?>[reviewJson(), reviewJson(stars: 5, words: '')],
      }));

Map<String, Object?> bodyOf(http.Request request) =>
    jsonDecode(request.body) as Map<String, Object?>;

void main() {
  final looks = <String, (FakeServer Function(), Widget Function(Deals))>{
    'an open problem': (
      () => serverWith(
        state: 'problem',
        can: <String>['right'],
        trust: trustJson(trouble: troubleJson()),
      ),
      (Deals d) => OrderPage(deals: d, orderId: orderId),
    ),
    'a decision and a review to write': (
      () => serverWith(
        state: 'done',
        trust: trustJson(
          trouble: troubleJson(state: 'decided', decision: 'part'),
          canReview: true,
        ),
      ),
      (Deals d) => OrderPage(deals: d, orderId: orderId),
    ),
    'both reviews': (
      () => serverWith(
        state: 'done',
        trust: trustJson(mine: reviewJson(stars: 5), theirs: reviewJson()),
      ),
      (Deals d) => OrderPage(deals: d, orderId: orderId),
    ),
    'the reviews of somebody': (
      () => serverWith(state: 'done', trust: trustJson()),
      (Deals d) =>
          ReviewsPage(api: d.api, person: Person.fromJson(person('Nadia'))),
    ),
    'the reasons': (
      FakeServer.new,
      (_) => Builder(
        builder: (BuildContext context) {
          final texts = Texts.of(context);
          return ReasonPage(
            title: texts.troubleStart,
            help: texts.troubleStartHelp,
            question: texts.troubleQuestion,
            reasons: <String, String>{
              for (final one in troubleReasons)
                one: troubleReasonText(one, texts),
            },
            wordsLabel: texts.troubleWords,
            wordsNeeded: true,
            onSend: (_, _, _) async {},
          );
        },
      ),
    ),
  };

  for (final MapEntry(key: name, value: (server, build)) in looks.entries) {
    testWidgets('$name fits 320 px with double letters', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final deals = await makeDeals(server());
      addTearDown(() => endDeals(deals));
      for (final locale in const <Locale>[Locale('en'), Locale('ar')]) {
        await tester.pumpWidget(app(deals, build(deals), locale: locale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$name $locale');
      }
    });

    testWidgets('$name can be read and pressed by everybody', (tester) async {
      useTallWindow(tester);
      final handle = tester.ensureSemantics();
      final deals = await makeDeals(server());
      addTearDown(() => endDeals(deals));
      for (final mode in const <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(app(deals, build(deals), mode: mode));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      }
      handle.dispose();
    });
  }

  testWidgets('a problem needs a reason and words, then a photo goes with it', (
    tester,
  ) async {
    useTallWindow(tester);
    var trust = trustJson();
    final server = serverWith(
      state: 'sent',
      can: <String>['right', 'problem'],
      trust: trust,
    );
    server.answers['GET $orderPath/trust'] = (_) => jsonOk(trust);
    server.answers['POST $orderPath/problem'] = (_) =>
        jsonOk(trust = trustJson(trouble: troubleJson()));
    server.answers['POST $orderPath/problem/photos'] = (_) =>
        jsonOk(trust, status: 201);
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(
      app(
        deals,
        OrderPage(
          deals: deals,
          orderId: orderId,
          photoPicker: FakePhotoPicker(
            galleryPhotos: List.generate(6, (_) => FakePhotoPicker.fakeImage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await press(tester, find.text('Something is wrong'));
    await press(tester, find.text('Send it'));
    expect(find.text('Choose one'), findsOneWidget);
    expect(find.text('Write a few words'), findsOneWidget);
    expect(server.askedFor('POST', '$orderPath/problem'), isEmpty);

    await press(tester, find.text('It came broken'));
    await tester.enterText(find.byType(TextField), ' The foot is bent ');
    await tester.pump();
    expect(find.text('Write a few words'), findsNothing);
    await press(tester, find.text('Send it'));
    final sent = server.askedFor('POST', '$orderPath/problem').single;
    expect(bodyOf(sent), <String, Object?>{
      'reason': 'damaged',
      'words': 'The foot is bent',
    });
    expect(sent.headers['Idempotency-Key'], isNotNull);
    expect(find.text('What is wrong'), findsOneWidget);

    // Six were chosen, four may go.
    await press(tester, find.text('Add a photo'));
    final photos = server.askedFor('POST', '$orderPath/problem/photos');
    expect(photos, hasLength(4));
    expect(
      photos.map((r) => r.headers['Idempotency-Key']).toSet(),
      hasLength(4),
    );
  });

  testWidgets('a review needs stars', (tester) async {
    useTallWindow(tester);
    final server = serverWith(state: 'done', trust: trustJson(canReview: true));
    server.answers['POST $orderPath/review'] = (_) =>
        jsonOk(trustJson(mine: reviewJson()), status: 201);
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(
      app(deals, OrderPage(deals: deals, orderId: orderId)),
    );
    await tester.pumpAndSettle();
    await press(tester, find.text('Send the review'));
    expect(server.askedFor('POST', '$orderPath/review'), isEmpty);

    await press(tester, find.byTooltip('4 stars out of 5'));
    await press(tester, find.text('Send the review'));
    expect(bodyOf(server.askedFor('POST', '$orderPath/review').single), {
      'stars': 4,
      'words': '',
    });
  });

  testWidgets('a page is reported once', (tester) async {
    useTallWindow(tester);
    final server = FakeServer();
    server.answers['POST /api/items/$itemId/reports'] = (_) =>
        http.Response('', 204);
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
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
    await press(tester, find.text('Report this page'));
    await press(tester, find.text('It is a copy'));
    await press(tester, find.text('Send it'));
    expect(find.text('Thank you. Our staff looks at it'), findsOneWidget);
    expect(server.askedFor('POST', '/api/items/$itemId/reports'), hasLength(1));
  });

  testWidgets('a wrong password keeps the account, closing deletes waiting', (
    tester,
  ) async {
    useTallWindow(tester);
    final server = FakeServer();
    server.answers['POST /api/me/close'] = (http.Request request) =>
        bodyOf(request)['password'] == 'right one'
        ? http.Response('', 204)
        : jsonProblem(401, 'wrong_password');
    final cache = MemoryCache();
    final deals = await makeDeals(server, cache: cache);
    addTearDown(() => endDeals(deals));
    final session = deals.shop.session;
    final memberId = session.member!.id;
    await cache.writeWaiting(memberId, <WaitingMessage>[
      const WaitingMessage(
        clientId: 'close-msg',
        talkId: talkId,
        body: 'Bye',
        state: WaitingState.waits,
      ),
    ]);
    await tester.pumpWidget(
      app(
        deals,
        Scaffold(
          body: CloseAccount(trusts: Trusts(deals.api), session: session),
        ),
      ),
    );
    Future<void> tryWith(String password) async {
      await tester.enterText(find.byType(TextField), password);
      await tester.pump();
      await press(
        tester,
        find.widgetWithText(FilledButton, 'Close it for good'),
      );
      await press(tester, find.text('Close it for good').last);
    }

    expect(find.textContaining('are erased'), findsOneWidget);
    await press(tester, find.text('Close it'));
    await tryWith('wrong one');
    expect(session.isSignedIn, isTrue);
    expect(await cache.readWaiting(memberId), hasLength(1));
    await tryWith('right one');
    expect(session.isSignedIn, isFalse);
    expect(await cache.readWaiting(memberId), isEmpty);
  });
}
