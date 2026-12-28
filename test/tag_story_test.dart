import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/parts/stamp.dart';
import 'package:passalong/parts/tag.dart';

import 'deal_fixtures.dart';
import 'deal_pages_test.dart' show app, press, useTallWindow;
import 'test_fixtures.dart';

void main() {
  testWidgets('saved with one press, forgotten with the next', (tester) async {
    useTallWindow(tester);
    final server = FakeServer();
    server.answers['GET /api/items/$itemId'] = (_) =>
        jsonOk(<String, Object?>{...sampleItemMap(), 'saved': false});
    for (final method in <String>['PUT', 'DELETE']) {
      server.answers['$method /api/items/$itemId/saved'] = (_) =>
          http.Response('', 204);
    }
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
    const help = 'You hear of it when the price goes down';
    expect(find.text(help), findsNothing);
    await press(tester, find.text('Save'));
    expect(server.askedFor('PUT', '/api/items/$itemId/saved'), hasLength(1));
    expect(find.text(help), findsOneWidget);
    await press(tester, find.text('Save'));
    expect(server.askedFor('DELETE', '/api/items/$itemId/saved'), hasLength(1));
    expect(find.text(help), findsNothing);
  });

  testWidgets('passing along opens the new draft with the same words', (
    tester,
  ) async {
    useTallWindow(tester);
    const draftId = '33333333-3333-3333-3333-3333333333aa';
    final server = FakeServer();
    server.answers['GET /api/orders/$orderId'] = (_) =>
        jsonOk(orderJson(state: 'done', version: 4, can: <String>['pass']));
    server.answers['POST /api/orders/$orderId/pass'] = (_) =>
        jsonOk(<String, Object?>{'itemId': draftId}, status: 201);
    server.answers['GET /api/items/$draftId'] = (_) => jsonOk(<String, Object?>{
      ...sampleItemMap(),
      'id': draftId,
      'title': 'Kettle with a story',
      'state': 'draft',
      'mine': true,
    });
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await tester.pumpWidget(
      app(deals, OrderPage(deals: deals, orderId: orderId)),
    );
    await tester.pumpAndSettle();
    await press(tester, find.text('Pass it along'));
    final asked = server.askedFor('POST', '/api/orders/$orderId/pass').single;
    expect(asked.headers['Idempotency-Key'], isNotNull);
    expect(find.byType(PutUpPage), findsOneWidget);
    expect(find.text('Kettle with a story'), findsOneWidget);
  });

  for (final still in <bool>[false, true]) {
    testWidgets('the price is written new, less movement: $still', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: still);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final deals = await makeDeals(FakeServer());
      addTearDown(() => endDeals(deals));
      Future<void> show(String text, String? old) => tester.pumpWidget(
        app(
          deals,
          Scaffold(
            body: Column(
              children: <Widget>[
                Tag(text: text, oldPrice: old),
                const StampDown(child: Text('Omar')),
              ],
            ),
          ),
        ),
      );
      await show(r'$40', null);
      await tester.pumpAndSettle();
      await show(r'$30', r'$40');
      await tester.pump();
      expect(
        find.byWidgetPredicate(
          (Widget w) => w is TweenAnimationBuilder<double>,
        ),
        still ? findsNothing : findsNWidgets(2),
      );
      expect(find.byType(Opacity), still ? findsNothing : findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text(r'$40'), findsOneWidget);
      expect(find.text(r'$30'), findsOneWidget);
      if (!still) {
        expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
      }
    });
  }
}
