import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:market/market.dart' as shop show Rules;
import 'package:passalong/data/models.dart';
import 'package:passalong/l10n/made/texts_ar.dart';
import 'package:passalong/l10n/made/texts_en.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/wallet_page.dart';
import 'package:passalong/parts/deal_text.dart';
import 'package:passalong/parts/order_sums.dart';

import 'deal_fixtures.dart';
import 'deal_pages_test.dart' show app, press, useTallWindow;
import 'test_fixtures.dart';

/// Sums that a person reads before money moves. The prices are odd on purpose:
/// with round ones a wrong rounding looks right.
void main() {
  testWidgets('what a thing costs in all, and the lowest price to offer', (
    tester,
  ) async {
    useTallWindow(tester);
    final server = FakeServer();
    server.answers['GET /api/items/$itemId'] = (_) =>
        jsonOk(sampleItemMap(price: 4011, postage: 333));
    server.answers['POST /api/items/$itemId/offers'] = (_) =>
        jsonOk(offerJson(), status: 201);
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
    // 5 % of 40.11 is 2.0055, so 2.01, and 0.50. With 40.11 and 3.33: 45.95.
    expect(
      find.text(
        '\u2068\$45.95\u2069 in all, with postage and '
        '\u2068\$2.51\u2069 for Passalong',
      ),
      findsOneWidget,
    );

    // 60 % of 40.11 is 24.066: 24.06 would be too low.
    await press(tester, find.text('Say a price'));
    expect(
      find.text('From \u2068\$24.07\u2069 to \u2068\$40.11\u2069'),
      findsOneWidget,
    );
    for (final (text, times) in const <(String, int)>[
      ('24.06', 0),
      ('40.12', 0),
      ('24.07', 1),
    ]) {
      await tester.enterText(find.byType(TextField).first, text);
      await press(tester, find.text('Send it'));
      expect(
        server.askedFor('POST', '/api/items/$itemId/offers'),
        hasLength(times),
        reason: text,
      );
    }
  });

  test('how long an order waits for its money is said for both ways', () {
    // An order from an offer waits longer than one from "Buy it".
    const rules = shop.Rules();
    final minutes = '${rules.buyNowPayWindow.inMinutes}';
    final hours = '${rules.offerPayWindow.inHours}';
    for (final (words, first, second) in <(String, String, String)>[
      (TextsEn().demoClockHelp, '$minutes minutes', '$hours hours'),
      (TextsAr().demoClockHelp, '$minutes دقيقة', '$hours ساعة'),
      (
        File('README.md').readAsStringSync(),
        'ends after $minutes minutes',
        'after $hours hours',
      ),
    ]) {
      expect(words, contains(first));
      expect(words, contains(second));
    }
  });

  testWidgets('every line of the sums is its own', (tester) async {
    useTallWindow(tester);
    final server = FakeServer();
    server.answers['GET /api/orders/$orderId'] = (_) =>
        jsonOk(<String, Object?>{
          ...orderJson(postage: 333),
          'price': 4011,
          'fee': 251,
          'total': 4595,
        });
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(
      app(deals, OrderPage(deals: deals, orderId: orderId)),
    );
    await tester.pumpAndSettle();
    final lines = tester.widgetList<SumLine>(find.byType(SumLine));
    expect(
      <String>[for (final line in lines) '${line.label} ${line.amount}'],
      <String>[
        r'Price $40.11',
        r'Postage $3.33',
        r'For Passalong $2.51',
        r'In all $45.95',
      ],
    );
  });

  for (final (refunded, words) in const <(int, String)>[
    (0, '\$44.50'),
    (150, '\$43'),
  ]) {
    testWidgets('what the seller got ($words)', (tester) async {
      useTallWindow(tester);
      final server = FakeServer();
      server.answers['GET /api/orders/$orderId'] = (_) =>
          jsonOk(<String, Object?>{
            ...orderJson(state: 'done', side: 'selling', can: <String>[]),
            'refunded': refunded,
          });
      final deals = await makeDeals(server);
      addTearDown(() => endDeals(deals));
      await tester.pumpWidget(
        app(deals, OrderPage(deals: deals, orderId: orderId)),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Done. \u2068$words\u2069 is in your wallet'),
        findsOneWidget,
      );
    });
  }

  testWidgets('nobody pays out more than there is', (tester) async {
    useTallWindow(tester);
    final server = FakeServer();
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(app(deals, WalletPage(deals: deals)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123.46');
    await press(tester, find.text('Pay out'));
    expect(server.askedFor('POST', '/api/me/payouts'), isEmpty);
    expect(
      find.text('From \u2068\$0.01\u2069 to \u2068\$123.45\u2069'),
      findsOneWidget,
    );
  });

  testWidgets('an older answer does not bring paid out money back', (
    tester,
  ) async {
    useTallWindow(tester);
    final server = FakeServer();
    Map<String, Object?> wallet(int free) => <String, Object?>{
      'free': free,
      'held': 0,
      'lines': <Object?>[],
    };
    server.answers['POST /api/me/payouts'] = (http.Request request) {
      expect(jsonDecode(request.body), containsPair('amount', 12345));
      return jsonOk(wallet(0), status: 201);
    };
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(app(deals, WalletPage(deals: deals)));
    await tester.pumpAndSettle();
    expect(find.text('\$123.45'), findsWidgets);

    final slow = Completer<http.Response>();
    server.answers['GET /api/me/wallet'] = (_) => slow.future;
    final again = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.enterText(find.byType(TextField), '123.45');
    await press(tester, find.text('Pay out'));
    slow.complete(jsonOk(wallet(12345)));
    await again;
    await tester.pumpAndSettle();
    expect(find.text('\$123.45'), findsNothing);
  });

  test('before the shop has answered, the app knows its real numbers', () {
    final real = Rules.fromJson(const shop.Rules().toJson());
    const known = Rules.fallback;
    expect(
      <Object>[
        known.currency,
        known.priceMin,
        known.priceMax,
        known.offerLowestPercent,
        known.feePercent,
        known.feeFixed,
        known.photosMax,
        known.photoBytesMax,
        known.titleMax,
        known.descriptionMax,
        known.messageMax,
      ],
      <Object>[
        real.currency,
        real.priceMin,
        real.priceMax,
        real.offerLowestPercent,
        real.feePercent,
        real.feeFixed,
        real.photosMax,
        real.photoBytesMax,
        real.titleMax,
        real.descriptionMax,
        real.messageMax,
      ],
    );
  });

  test('the app says the same sums as the shop, for every price', () {
    const real = shop.Rules();
    final shown = Rules.fromJson(real.toJson());
    for (var price = real.priceMin; price <= 20000; price++) {
      expect(feeFor(price, shown), real.feeFor(price));
      expect(lowestOffer(price, shown), real.lowestOffer(price));
    }
  });
}
