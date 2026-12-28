import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market.dart' show Ledger;
import 'package:passalong/data/deals.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/pay_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/pages/start_page.dart';
import 'package:passalong/pages/talk_page.dart';
import 'package:passalong/pages/wallet_page.dart';
import 'package:passalong/parts/item_buyer.dart';
import 'package:passalong/parts/small.dart';
import 'package:passalong/parts/stars.dart';

import 'visit.dart';
import 'walk.dart';

/// Presses everything three times, or twice when the finger is slow.
class _Fast {
  _Fast(this.visit, this.gap);

  final Visit visit;
  final int gap;
  WidgetTester get tester => visit.tester;
  Deals get deals => tester
      .widget<StartPage>(find.byType(StartPage, skipOffstage: false))
      .deals;

  Future<void> press(Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    final place = tester.getCenter(finder.first);
    for (var i = 0; i < (gap > 200 ? 2 : 3); i++) {
      await tester.tapAt(place);
      if (gap > 0) {
        await tester.pump(Duration(milliseconds: gap));
      }
    }
    // Several answers may still be on their way, one after the other.
    for (var i = 0; i < 5; i++) {
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // All went well, so nothing may look as if it did not.
    for (final line in tester.widgetList<ProblemLine>(
      find.byType(ProblemLine),
    )) {
      expect(line.problem?.code, isNull, reason: '$finder');
    }
    for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(field.decoration?.errorText, isNull, reason: '$finder');
    }
  }

  /// Back twice is back twice, so this one is pressed once.
  Future<void> back() async {
    await visit.back();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  Future<void> say(String text) => press(find.text(text));
  Future<void> button(String text) =>
      press(find.widgetWithText(FilledButton, text));
  Future<void> goOnAs(String name) =>
      press(find.text(visit.texts.demoGoOnAs('\u2068$name\u2069')));

  /// How many pages of this kind lie on top of each other.
  void isOnce(Type page) =>
      expect(find.byType(page, skipOffstage: false), findsOneWidget);

  Future<List<Order>> orders({required bool buying}) async =>
      (await tester.runAsync(
        () => deals.orders(buying ? DealSide.buying : DealSide.selling),
      ))!.rows;
}

void main() {
  testWidgets('three presses on one picture let one day pass, not three', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    await buyTheMirror(visit);
    final before = visit.demo.market.now;
    await _Fast(visit, 0).say(visit.texts.demoDayLater);
    expect(visit.demo.market.now.difference(before).inHours, 24);
    await visit.end();
  });

  testWidgets('paid is paid, also when the page below has loaded again', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    await visit.be('Omar');
    await visit.openThing(chair);
    await visit.press(find.byType(FilledButton));
    // It is reserved now, so the part that waits for the payment is gone.
    tester
        .widget<ItemBuyer>(find.byType(ItemBuyer, skipOffstage: false))
        .onChanged();
    await tester.pumpAndSettle();
    expect(find.byType(ItemBuyer, skipOffstage: false), findsNothing);
    await visit.press(find.widgetWithText(FilledButton, payLabel(visit)));
    expect(find.byType(OrderPage), findsOneWidget);
    await visit.end();
  });

  for (final (gap, slow) in const <(int, int?)>[
    (0, null),
    (60, null),
    (150, null),
    (250, null),
    (0, 200),
    (60, 200),
    (150, 200),
    (250, 200),
  ]) {
    final how = '$gap ms between, ${slow == null ? 'at once' : 'slow'}';

    Future<_Fast> begin(WidgetTester tester) async {
      final visit = await Visit.begin(
        tester,
        slow: slow == null ? null : Duration(milliseconds: slow),
      );
      final fast = _Fast(visit, gap);
      await fast.say(visit.texts.demoOpen);
      await fast.press(find.textContaining('Omar'));
      return fast;
    }

    testWidgets('a sale with fast fingers is one sale ($how)', (tester) async {
      final fast = await begin(tester);
      final visit = fast.visit;
      final texts = visit.texts;
      final before = visit.demo.market.ledger.transfers.length;
      await tester.scrollUntilVisible(
        find.textContaining(chair),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await fast.press(find.textContaining(chair));
      fast.isOnce(ItemPage);
      await fast.press(find.byType(FilledButton));
      fast.isOnce(PayPage);
      await fast.press(
        find.descendant(
          of: find.byType(PayPage),
          matching: find.byType(FilledButton),
        ),
      );
      fast.isOnce(OrderPage);
      await fast.goOnAs('Nadia Selim');
      await fast.button(texts.orderHandedOver);
      await fast.goOnAs('Omar Haddad');
      await fast.button(texts.orderRight);
      expect(find.byType(AlertDialog), findsOneWidget);
      await fast.button(texts.sure);
      await visit.press(
        find.descendant(
          of: find.byType(StarInput),
          matching: find.byType(IconButton),
        ),
      );
      await fast.button(texts.reviewSend);
      expect(find.text(texts.reviewMine), findsOneWidget);
      await fast.say(texts.orderPass);
      // One more than the one that always waits on the start page.
      expect(find.byType(PutUpPage, skipOffstage: false), findsNWidgets(2));
      await fast.back();
      await fast.goOnAs('Nadia Selim');
      final wallet = Ledger.wallet(fast.deals.shop.session.member!.id);
      final had = visit.demo.market.ledger.balance(wallet);
      await fast.back();
      await visit.say(texts.navMine);
      await fast.press(find.text(texts.walletTitle));
      fast.isOnce(WalletPage);
      await tester.enterText(find.byType(TextField), '1');
      await fast.button(texts.walletPayoutSend);
      expect(visit.demo.market.ledger.balance(wallet), had - 100);
      expect(find.text(texts.walletPayoutDone(r'$1')), findsOneWidget);
      expect(
        visit.demo.market.ledger.transfers.skip(before).map((one) => one.kind),
        <String>['pay', 'settle', 'payout'],
      );
      await visit.end();
    });

    testWidgets('an offer and words go out once ($how)', (tester) async {
      final fast = await begin(tester);
      final visit = fast.visit;
      final texts = visit.texts;
      await tester.scrollUntilVisible(
        find.textContaining(thing),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await fast.press(find.textContaining(thing));
      await fast.say(texts.buySayPrice);
      await tester.enterText(find.byType(TextField).first, '30');
      await fast.button(texts.buySendPrice);
      fast.isOnce(TalkPage);
      // "Buy it" stands where the form stood.
      expect(find.byType(PayPage, skipOffstage: false), findsNothing);
      expect(await fast.orders(buying: true), isEmpty);
      await tester.enterText(find.byType(TextField).last, 'Only once');
      await fast.press(find.byIcon(Icons.send));
      expect(find.textContaining('Only once'), findsOneWidget);
      await fast.goOnAs('Nadia Selim');
      expect(find.textContaining('Only once'), findsOneWidget);
      await fast.button(texts.offerTake);
      expect(find.text(texts.talkSeeOrder), findsOneWidget);
      await visit.end();
    });
  }
}
