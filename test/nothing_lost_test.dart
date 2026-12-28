import 'package:flutter/material.dart' hide Ink;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:passalong/data/api.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/pages/sign_in_page.dart';

import 'deal_fixtures.dart';
import 'deal_pages_test.dart' show app, press, useTallWindow;
import 'test_fixtures.dart';

/// Some phones lose the key of their safe place.
class _BrokenSafe extends MemoryTokenStore {
  _BrokenSafe(super.token);

  @override
  Future<void> write(String token) async =>
      throw PlatformException(code: 'KeyStoreException');
}

void main() {
  testWidgets('a phone that cannot keep the token still signs in', (
    tester,
  ) async {
    useTallWindow(tester);
    final server = FakeServer();
    server.answers['POST /api/sessions'] = (_) =>
        jsonOk(sampleSessionMap(), status: 201);
    final safe = _BrokenSafe('the-token-of-somebody-else');
    final api = Api(baseUrl: 'http://example.test', client: server.client);
    final cache = MemoryCache();
    final session = Session(api: api, tokenStore: safe, cache: cache);
    final shop = Shop(api: api, session: session, cache: cache);
    final deals = quietDeals(shop);
    await tester.pumpWidget(
      app(deals, SignInPage(session: session, shop: shop)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'a@b.test');
    await tester.enterText(find.byType(TextField).last, 'long enough');
    final button = find.widgetWithText(FilledButton, 'Sign in');
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(session.isSignedIn, isTrue);
    expect(api.token, isNotNull);
    // Opened again, nobody is signed in: above all not the one before.
    expect(await safe.read(), isNull);
  });

  group('changed on another phone', () {
    const before = ItemDraft(
      title: 'Kettle',
      description: 'Old',
      category: 'home',
      details: <String, String>{'brand': 'A', 'size': 'S'},
      price: 4000,
      postage: 300,
    );
    const latest = ItemDraft(
      title: 'Brass kettle',
      description: 'Newer',
      category: 'home',
      details: <String, String>{'brand': 'B', 'size': 'M'},
      price: 9900,
      postage: 500,
    );

    test('only what this person changed stays', () {
      final mine = before.copyWith(
        description: 'My words',
        details: <String, String>{'brand': 'A', 'size': 'XL'},
      );
      final now = mine.over(latest, before: before);
      expect(now.title, 'Brass kettle');
      expect(now.price, 9900);
      expect(now.postage, 500);
      expect(now.description, 'My words');
      expect(now.details, <String, String>{'brand': 'B', 'size': 'XL'});
      // A price that was taken away here stays away.
      expect(
        before.copyWith(clearPrice: true).over(latest, before: before).price,
        isNull,
      );
    });

    test('details stay with their category', () {
      final moved = before.copyWith(
        category: 'books',
        details: const <String, String>{'author': 'Me'},
      );
      final own = moved.over(latest, before: before);
      expect(own.category, 'books');
      expect(own.details, <String, String>{'author': 'Me'});
      const elsewhere = ItemDraft(
        category: 'clothes',
        details: <String, String>{'size': '40'},
      );
      final theirs = before.over(elsewhere, before: before);
      expect(theirs.category, 'clothes');
      expect(theirs.details, <String, String>{'size': '40'});
    });

    testWidgets('the page shows it, and saving does not undo it', (
      tester,
    ) async {
      useTallWindow(tester);
      final server = FakeServer();
      final sent = <http.Request>[];
      server.answers['GET /api/items/$itemId'] = (_) =>
          jsonOk(<String, Object?>{
            ...sampleItemMap(
              mine: true,
              version: 2,
              title: 'Title from the other phone',
              price: 9900,
              postage: 555,
            ),
            'details': <String, Object?>{'material': 'steel', 'year': '2001'},
          });
      server.answers['PUT /api/items/$itemId'] = (http.Request request) {
        sent.add(request);
        return sent.length == 1
            ? jsonProblem(409, 'version_old')
            : jsonOk(sampleItemMap(mine: true, version: 3));
      };
      final deals = await makeDeals(server);
      addTearDown(() => endDeals(deals));
      await tester.pumpWidget(
        app(
          deals,
          PutUpPage(
            shop: deals.shop,
            photoPicker: FakePhotoPicker(),
            editingItem: Item.fromJson(sampleItemMap(mine: true)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        'My new words',
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await press(tester, find.text('Load latest'));

      expect(
        find.widgetWithText(TextField, 'Title from the other phone'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, '99'), findsOneWidget);
      expect(find.widgetWithText(TextField, '5.55'), findsOneWidget);
      expect(find.widgetWithText(TextField, '2001'), findsOneWidget);
      expect(find.widgetWithText(TextField, '1998'), findsNothing);
      expect(find.widgetWithText(TextField, 'My new words'), findsOneWidget);

      await press(tester, find.byType(FilledButton).last);
      expect(sent.last.body, contains('"title":"Title from the other phone"'));
      expect(sent.last.body, contains('"price":9900'));
      expect(sent.last.body, contains('"postage":555'));
      expect(sent.last.body, contains('"year":"2001"'));
      expect(sent.last.body, contains('"description":"My new words"'));
      expect(sent.last.body, contains('"version":2'));
    });
  });

  group('the answer to a payment got lost', () {
    Future<FakeServer> payTwice(
      WidgetTester tester, {
      required http.Response Function() orderNow,
    }) async {
      useTallWindow(tester);
      final server = FakeServer();
      var asked = 0;
      server.answers['POST /api/orders/$orderId/pay'] = (_) {
        asked++;
        if (asked == 1) {
          throw http.ClientException('Cut in the middle');
        }
        return jsonProblem(409, 'wrong_state');
      };
      final deals = await makeDeals(server);
      addTearDown(() => endDeals(deals));
      await tester.pumpWidget(
        app(deals, OrderPage(deals: deals, orderId: orderId)),
      );
      await tester.pumpAndSettle();
      await press(tester, find.text('Pay \u2068\$47\u2069'));
      await press(tester, find.text('Fill in an invented address'));
      final pay = find.widgetWithText(FilledButton, 'Pay \u2068\$47\u2069');
      await press(tester, pay);
      server.answers['GET /api/orders/$orderId'] = (_) => orderNow();
      await tester.enterText(find.byType(TextField).at(1), 'Another street 5');
      await press(tester, pay);
      expect(asked, 2);
      return server;
    }

    const gone = 'This order can no longer be paid';

    testWidgets('it is paid, and the order says so', (tester) async {
      await payTwice(
        tester,
        orderNow: () =>
            jsonOk(orderJson(state: 'held', version: 2, can: <String>[])),
      );
      expect(find.text(gone), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(OrderPage), findsOneWidget);
      expect(find.text('Pay \u2068\$47\u2069'), findsNothing);
    });

    testWidgets('it was not paid, and is over', (tester) async {
      await payTwice(
        tester,
        orderNow: () => jsonOk(<String, Object?>{
          ...orderJson(state: 'cancelled', version: 2, can: <String>[]),
          'paidAt': null,
        }),
      );
      expect(find.text(gone), findsOneWidget);
    });

    testWidgets('nobody knows yet: no false word, and the button asks again', (
      tester,
    ) async {
      final server = await payTwice(
        tester,
        orderNow: () => throw http.ClientException('Still cut'),
      );
      expect(find.text(gone), findsNothing);
      expect(find.text('Could not reach the server'), findsOneWidget);
      server.answers['GET /api/orders/$orderId'] = (_) =>
          jsonOk(orderJson(state: 'held', version: 2, can: <String>[]));
      await press(
        tester,
        find.widgetWithText(FilledButton, 'Pay \u2068\$47\u2069'),
      );
      expect(find.byType(TextField), findsNothing);
    });
  });
}
