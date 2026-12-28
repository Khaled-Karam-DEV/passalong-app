import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/deals.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/parts/stamp.dart';
import 'package:passalong/parts/tag.dart';

import 'deal_fixtures.dart';
import 'deal_pages_test.dart' show app, press, useTallWindow;
import 'test_fixtures.dart';

List<String> _names(WidgetTester tester) => <String>[
  for (final owner in tester.widget<Tag>(find.byType(Tag)).owners) owner.name,
];

Json _done({String side = 'buying'}) => <String, Object?>{
  ...orderJson(state: 'done', side: side, version: 4, can: <String>['pass']),
  'events': <Object?>[
    <String, Object?>{
      'at': '2026-02-03T10:00:00Z',
      'actor': 'buyer',
      'kind': 'done',
    },
  ],
};

Future<Deals> _open(
  WidgetTester tester,
  FakeServer server, {
  bool still = false,
}) async {
  useTallWindow(tester);
  final deals = await makeDeals(server);
  addTearDown(() => endDeals(deals));
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: const Size(412, 2400),
        disableAnimations: still,
      ),
      child: app(deals, OrderPage(deals: deals, orderId: orderId)),
    ),
  );
  return deals;
}

void main() {
  for (final side in const <String>['buying', 'selling']) {
    testWidgets('a finished sale puts the new owner on the tag ($side)', (
      tester,
    ) async {
      final server = FakeServer();
      server.answers['GET /api/orders/$orderId'] = (_) =>
          jsonOk(_done(side: side));
      await _open(tester, server);
      await tester.pumpAndSettle();
      expect(_names(tester), <String>['Tariq', 'Nadia', 'Omar']);
      final tag = tester.widget<Tag>(find.byType(Tag));
      expect(tag.owners.last.since, DateTime.utc(2026, 2, 3, 10));
      expect(tag.text, r'$40');
      expect(tag.size, TagSize.large);
    });
  }

  testWidgets('only the new stamp comes down, after the swing', (tester) async {
    final server = FakeServer();
    server.answers['GET /api/orders/$orderId'] = (_) => jsonOk(_done());
    await _open(tester, server);
    for (var i = 0; i < 100 && find.byType(Tag).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    final falling = find.descendant(
      of: find.byType(StampDown),
      matching: find.byType(Opacity),
    );
    double seen() => tester.widget<Opacity>(falling).opacity;
    expect(falling, findsOneWidget);
    expect(seen(), 0);
    await tester.pump(const Duration(milliseconds: 500));
    expect(seen(), 0);
    await tester.pump(const Duration(milliseconds: 230));
    expect(seen(), inExclusiveRange(0.1, 0.9));
    await tester.pumpAndSettle();
    expect(seen(), 1);
  });

  testWidgets('with less movement the finished tag is there at once', (
    tester,
  ) async {
    final server = FakeServer();
    server.answers['GET /api/orders/$orderId'] = (_) => jsonOk(_done());
    await _open(tester, server, still: true);
    await tester.pumpAndSettle();
    expect(_names(tester).last, 'Omar');
    expect(
      find.descendant(
        of: find.byType(StampDown),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
  });

  for (final state in const <String>[
    'to_pay',
    'held',
    'sent',
    'problem',
    'cancelled',
    'refunded',
  ]) {
    testWidgets('no new owner before it is right ($state)', (tester) async {
      final server = FakeServer();
      server.answers['GET /api/orders/$orderId'] = (_) =>
          jsonOk(orderJson(state: state, can: <String>[]));
      await _open(tester, server);
      await tester.pumpAndSettle();
      expect(find.byType(Tag), findsNothing);
      expect(server.askedFor('GET', '/api/items/$itemId'), isEmpty);
    });
  }

  testWidgets('a thing that is gone leaves the order as it was', (
    tester,
  ) async {
    var gone = true;
    final server = FakeServer();
    server.answers['GET /api/orders/$orderId'] = (_) => jsonOk(_done());
    server.answers['GET /api/items/$itemId'] = (_) =>
        gone ? jsonProblem(404, 'not_found') : jsonOk(sampleItemMap());
    await _open(tester, server);
    await tester.pumpAndSettle();
    expect(find.byType(Tag), findsNothing);
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Pass it along'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Pulling the page down asks once more.
    gone = false;
    await tester.fling(find.byType(ListView), const Offset(0, 900), 2000);
    await tester.pumpAndSettle();
    expect(_names(tester).last, 'Omar');
  });

  group('passed along', () {
    const draftId = '33333333-3333-3333-3333-3333333333aa';
    Json passed(String state) => <String, Object?>{
      ...sampleItemMap(id: draftId, title: 'Kettle with a story', mine: true),
      'state': state,
    };

    FakeServer server() {
      final server = FakeServer();
      server.answers['GET /api/orders/$orderId'] = (_) => jsonOk(_done());
      server.answers['POST /api/orders/$orderId/pass'] = (_) =>
          jsonOk(<String, Object?>{'itemId': draftId}, status: 201);
      server.answers['GET /api/items/$draftId'] = (_) =>
          jsonOk(passed('draft'));
      server.answers['PUT /api/items/$draftId'] = (_) =>
          jsonOk(passed('draft'));
      server.answers['POST /api/items/$draftId/publish'] = (_) {
        server.answers['GET /api/items/$draftId'] = (_) =>
            jsonOk(passed('live'));
        return jsonOk(passed('live'));
      };
      return server;
    }

    testWidgets('and put up, the thing itself opens', (tester) async {
      await _open(tester, server());
      await tester.pumpAndSettle();
      await press(tester, find.text('Pass it along'));
      expect(find.byType(PutUpPage), findsOneWidget);
      await press(tester, find.text('Put it up'));
      expect(find.byType(PutUpPage), findsNothing);
      expect(tester.widget<ItemPage>(find.byType(ItemPage)).itemId, draftId);
      // One step back is the order, not the form.
      await press(tester, find.byType(BackButton));
      expect(find.byType(OrderPage), findsOneWidget);
    });

    testWidgets('and left as a draft, the order stays', (tester) async {
      await _open(tester, server());
      await tester.pumpAndSettle();
      await press(tester, find.text('Pass it along'));
      await press(tester, find.byType(BackButton));
      expect(find.byType(PutUpPage), findsNothing);
      expect(find.byType(ItemPage), findsNothing);
      expect(find.byType(OrderPage), findsOneWidget);
    });
  });
}
