import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/deals.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/pay_page.dart';
import 'package:passalong/pages/start_page.dart';
import 'package:passalong/parts/calm.dart';

import 'visit.dart';
import 'walk.dart';

/// Lets answers come that are still on their way.
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.pumpAndSettle();
}

Future<void> _phoneBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await _wait(tester);
}

Deals _deals(WidgetTester tester) =>
    tester.widget<StartPage>(find.byType(StartPage, skipOffstage: false)).deals;

Future<List<Order>> _orders(WidgetTester tester) async =>
    (await tester.runAsync(() => _deals(tester).orders(DealSide.buying)))!.rows;

void main() {
  // The shop hears of it after 200 ms, the app hears back after 400.
  for (final after in const <int>[0, 50, 250]) {
    testWidgets('back $after ms after "Pay": paid once, and it says so', (
      tester,
    ) async {
      final visit = await Visit.begin(
        tester,
        slow: const Duration(milliseconds: 400),
      );
      final texts = visit.texts;
      await visit.say(texts.demoOpen);
      await _wait(tester);
      await visit.press(find.textContaining('Omar'));
      await _wait(tester);
      await visit.openThing(chair);
      await _wait(tester);
      await visit.press(find.byType(FilledButton));
      await _wait(tester);
      expect(find.byType(PayPage), findsOneWidget);
      if (find.text(texts.payFill).evaluate().isNotEmpty) {
        await visit.say(texts.payFill);
      }
      final before = visit.demo.market.ledger.transfers.length;
      final pay = find.widgetWithText(FilledButton, payLabel(visit));
      await tester.ensureVisible(pay);
      await tester.pumpAndSettle();
      await tester.pump(Calm.moment);
      await tester.tap(pay);
      await tester.pump(Duration(milliseconds: after));
      await tester.binding.handlePopRoute();
      await _wait(tester);
      expect(tester.takeException(), isNull);
      expect(
        visit.demo.market.ledger.transfers.skip(before).map((one) => one.kind),
        <String>['pay'],
      );
      expect((await _orders(tester)).single.state, OrderState.held);
      // What stands on the screen is the truth, without loading by hand.
      expect(find.byType(OrderPage), findsOneWidget);
      expect(find.textContaining(firstWords(texts)), findsNothing);
      await visit.end();
    });
  }

  testWidgets('back from a dialog and from a half-written offer does nothing', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    final texts = visit.texts;
    await visit.be('Omar');
    await visit.openThing(thing);
    await visit.say(texts.buySayPrice);
    await tester.enterText(find.byType(TextField).first, '30');
    await _phoneBack(tester);
    expect(find.byType(ItemPage), findsNothing);
    expect((await tester.runAsync(_deals(tester).talks))!.rows, isEmpty);
    await visit.openThing(chair);
    await visit.press(find.byType(FilledButton));
    await visit.press(find.widgetWithText(FilledButton, payLabel(visit)));
    await visit.goOnAs('Nadia Selim');
    await visit.say(texts.orderHandedOver);
    await visit.goOnAs('Omar Haddad');
    final before = visit.demo.market.ledger.transfers.length;
    final right = find.widgetWithText(FilledButton, texts.orderRight);
    await visit.press(right);
    expect(find.byType(AlertDialog), findsOneWidget);
    await _phoneBack(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(OrderPage), findsOneWidget);
    expect(right, findsOneWidget);
    expect(visit.demo.market.ledger.transfers.length, before);
    await visit.end();
  });
}
