import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:passalong/data/deals.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/news_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/orders_page.dart';
import 'package:passalong/pages/pay_page.dart';
import 'package:passalong/pages/saved_page.dart';
import 'package:passalong/pages/talk_page.dart';
import 'package:passalong/pages/talks_page.dart';
import 'package:passalong/pages/wallet_page.dart';
import 'package:passalong/parts/deals_scope.dart';
import 'package:passalong/parts/look.dart';
import 'package:passalong/parts/offer_card.dart';
import 'package:passalong/parts/status_rows.dart';

import 'deal_fixtures.dart';
import 'test_fixtures.dart';

Widget app(
  Deals deals,
  Widget home, {
  Locale locale = const Locale('en'),
  ThemeMode mode = ThemeMode.light,
}) => MaterialApp(
  theme: lightTheme(),
  darkTheme: darkTheme(),
  themeMode: mode,
  locale: locale,
  localizationsDelegates: Texts.localizationsDelegates,
  supportedLocales: Texts.supportedLocales,
  builder: (BuildContext context, Widget? child) =>
      DealsScope(deals: deals, child: child!),
  home: home,
);

/// A list builds only what is near the window. A tall one has everything.
void useTallWindow(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  final pages = <String, Widget Function(Deals deals)>{
    'talks': (Deals d) => Scaffold(
      body: SafeArea(child: TalksPage(deals: d)),
    ),
    'talk': (Deals d) => TalkPage(deals: d, talkId: talkId),
    'order to pay': (Deals d) =>
        OrderPage(deals: d, orderId: orderId, withTalk: true),
    'orders': (Deals d) => OrdersPage(deals: d),
    'pay': (Deals d) => PayPage(deals: d, order: Order.fromJson(orderJson())),
    'wallet': (Deals d) => WalletPage(deals: d),
    'news': (Deals d) => NewsPage(deals: d),
    'saved': (Deals d) =>
        SavedPage(shop: d.shop, photoPicker: FakePhotoPicker()),
    'item for a buyer': (Deals d) =>
        ItemPage(itemId: itemId, shop: d.shop, photoPicker: FakePhotoPicker()),
  };

  for (final MapEntry(key: name, value: build) in pages.entries) {
    testWidgets('$name fits 320 px with double letters', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final deals = await makeDeals(FakeServer());
      addTearDown(() => endDeals(deals));
      for (final locale in const <Locale>[Locale('en'), Locale('ar')]) {
        await tester.pumpWidget(app(deals, build(deals), locale: locale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$name $locale');
        expect(find.byType(RetryRow), findsNothing, reason: '$name $locale');
      }
    });

    testWidgets('$name can be read and pressed by everybody', (tester) async {
      useTallWindow(tester);
      final handle = tester.ensureSemantics();
      final deals = await makeDeals(FakeServer());
      addTearDown(() => endDeals(deals));
      for (final mode in const <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(app(deals, build(deals), mode: mode));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      }
      handle.dispose();
    });
  }

  testWidgets('paying again after a lost answer uses the same key', (
    tester,
  ) async {
    useTallWindow(tester);
    final server = FakeServer();
    final keys = <String?>[];
    server.answers['POST /api/orders/$orderId/pay'] = (http.Request request) {
      keys.add(request.headers['Idempotency-Key']);
      if (keys.length == 1) {
        throw http.ClientException('Cut in the middle');
      }
      return jsonOk(orderJson(state: 'held', version: 2, can: <String>[]));
    };
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(
      app(deals, OrderPage(deals: deals, orderId: orderId)),
    );
    await tester.pumpAndSettle();
    await press(tester, find.text('Pay \u2068\$47\u2069'));

    // Nothing is sent while the address is empty.
    await press(
      tester,
      find.widgetWithText(FilledButton, 'Pay \u2068\$47\u2069'),
    );
    expect(keys, isEmpty);
    expect(find.text('Please fill this in'), findsWidgets);

    await press(tester, find.text('Fill in an invented address'));
    await press(
      tester,
      find.widgetWithText(FilledButton, 'Pay \u2068\$47\u2069'),
    );
    expect(find.text('Could not reach the server'), findsOneWidget);
    await press(
      tester,
      find.widgetWithText(FilledButton, 'Pay \u2068\$47\u2069'),
    );
    expect(keys, hasLength(2));
    expect(keys.first, isNotNull);
    expect(keys.last, keys.first);
    // Back on the order, which is paid now.
    expect(find.textContaining('Now it is up to'), findsOneWidget);
  });

  testWidgets('handing over asks for no address and sends none', (
    tester,
  ) async {
    useTallWindow(tester);
    final server = FakeServer();
    server.answers['POST /api/orders/$orderId/pay'] = (_) =>
        jsonOk(orderJson(state: 'held', postage: 0, can: <String>[]));
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(
      app(
        deals,
        PayPage(deals: deals, order: Order.fromJson(orderJson(postage: 0))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Postage'), findsNothing);
    await press(tester, find.byType(FilledButton));
    final body = server
        .askedFor('POST', '/api/orders/$orderId/pay')
        .single
        .body;
    expect(jsonDecode(body), <String, Object?>{'card': 'good'});
  });

  testWidgets('the seller takes an offer inside the talk', (tester) async {
    useTallWindow(tester);
    final server = FakeServer();
    server.answers['POST /api/offers/$offerId/accept'] = (_) {
      server.answers['GET /api/talks/$talkId/messages'] = (_) =>
          jsonOk(<String, Object?>{
            'messages': <Object?>[
              messageJson(5, orderKind: 'began'),
              messageJson(
                3,
                offer: offerJson(state: 'accepted', can: <String>[]),
              ),
            ],
          });
      return jsonOk(orderJson(side: 'selling'), status: 201);
    };
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(app(deals, TalkPage(deals: deals, talkId: talkId)));
    await tester.pumpAndSettle();
    await press(tester, find.text('Take it'));
    expect(find.text('Take it'), findsNothing);
    expect(find.text('Taken'), findsOneWidget);
    expect(find.text('Reserved. Waiting for the payment'), findsWidgets);
  });

  testWidgets('"Take it" stays closed until the new state is on the page', (
    tester,
  ) async {
    useTallWindow(tester);
    final server = FakeServer();
    const path = '/api/offers/$offerId/accept';
    server.answers['POST $path'] = (_) =>
        jsonOk(offerJson(state: 'accepted', can: const <String>[]));
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    final loading = Completer<void>();
    await tester.pumpWidget(
      app(
        deals,
        Scaffold(
          body: OfferCard(
            deals: deals,
            offer: Offer.fromJson(offerJson()),
            onChanged: () => loading.future,
          ),
        ),
      ),
    );
    final take = find.widgetWithText(FilledButton, 'Take it');
    await press(tester, take);
    expect(server.askedFor('POST', path), hasLength(1));
    expect(tester.widget<FilledButton>(take).onPressed, isNull);
    await press(tester, take);
    expect(server.askedFor('POST', path), hasLength(1));
    loading.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(take).onPressed, isNotNull);
  });

  testWidgets('a price outside the limits is not sent', (tester) async {
    useTallWindow(tester);
    final server = FakeServer();
    server.answers['POST /api/items/$itemId/offers'] = (_) =>
        jsonOk(offerJson(side: 'buying', can: <String>[]), status: 201);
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
    await press(tester, find.text('Say a price'));
    await tester.enterText(find.byType(TextField), '23.99');
    await press(tester, find.text('Send it'));
    expect(server.askedFor('POST', '/api/items/$itemId/offers'), isEmpty);
    await tester.enterText(find.byType(TextField), '24');
    await press(tester, find.text('Send it'));
    expect(
      server.askedFor('POST', '/api/items/$itemId/offers').single.body,
      '{"amount":2400}',
    );
    // The offer is shown where it can be talked about.
    expect(find.byType(TalkPage), findsOneWidget);
  });

  testWidgets('a price is typed into the price, not into the message', (
    tester,
  ) async {
    useTallWindow(tester);
    final server = FakeServer();
    server.answers['GET /api/talks/$talkId'] = (_) =>
        jsonOk(talkJson(side: 'buying', otherName: 'Nadia'));
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(app(deals, TalkPage(deals: deals, talkId: talkId)));
    await tester.pumpAndSettle();
    await press(tester, find.byType(TextField));
    await press(tester, find.text('Say a price'));
    final price = find.widgetWithText(TextField, 'Your price');
    expect(tester.widget<TextField>(price).focusNode!.hasFocus, isTrue);
  });

  testWidgets('a kind of news we do not know is left out', (tester) async {
    useTallWindow(tester);
    final server = FakeServer();
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(app(deals, NewsPage(deals: deals)));
    await tester.pumpAndSettle();
    expect(find.textContaining('says'), findsOneWidget);
    expect(server.askedFor('PUT', '/api/me/news/seen'), hasLength(1));
  });
}
