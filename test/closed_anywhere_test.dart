import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/talk_page.dart';
import 'package:passalong/parts/stars.dart';

import 'visit.dart';

/// Every word that stands on the page, from the top to the bottom.
List<String> _words(WidgetTester tester) => <String>[
  for (final text in tester.widgetList<Text>(find.byType(Text)))
    text.data ?? text.textSpan!.toPlainText(),
];

/// From wherever, over "Mine", to the order or the talk about the mirror.
Future<void> _goTo(Visit visit, Type page) async {
  final tester = visit.tester;
  final texts = visit.texts;
  tester
      .state<NavigatorState>(find.byType(Navigator).first)
      .popUntil((Route<void> route) => route.isFirst);
  await tester.pumpAndSettle();
  if (page == TalkPage) {
    await visit.say(texts.navTalks);
  } else {
    await visit.say(texts.navMine);
    await visit.press(find.text(texts.orderListTitle));
    if (find.textContaining(thing).evaluate().isEmpty) {
      await visit.say(texts.orderSelling);
    }
  }
  await visit.press(find.textContaining(thing).hitTestable());
  expect(find.byType(page), findsOneWidget);
}

void main() {
  testWidgets('closed after every step of a sale, nothing is lost or doubled', (
    tester,
  ) async {
    // Tall, so that the whole page stands there to be compared.
    const size = Size(400, 3000);
    var visit = await Visit.begin(tester, size: size);
    final texts = visit.texts;
    var closed = 0;

    Future<void> close(Type page) async {
      await _goTo(visit, page);
      final words = _words(tester);
      final before = visit.demo.market.ledger;
      await visit.end();
      await visit.demo.market.written;
      visit = await Visit.begin(
        tester,
        size: size,
        journal: visit.journal,
        tokens: visit.tokens,
      );
      final after = visit.demo.market.ledger;
      expect(after.balances, before.balances);
      expect(
        after.transfers.map((one) => (one.kind, one.at, one.orderId)),
        before.transfers.map((one) => (one.kind, one.at, one.orderId)),
      );
      await _goTo(visit, page);
      expect(_words(tester), words);
      closed++;
    }

    Future<void> button(String text) =>
        visit.press(find.widgetWithText(FilledButton, text));

    await visit.be('Omar');
    await visit.openThing(thing);
    await visit.say(texts.buySayPrice);
    await tester.enterText(find.byType(TextField).first, '30');
    await visit.say(texts.buySendPrice);
    await close(TalkPage);
    await tester.enterText(find.byType(TextField).last, 'Is it heavy?');
    await visit.press(find.byIcon(Icons.send));
    await close(TalkPage);
    await visit.goOnAs('Nadia Selim');
    await close(TalkPage);
    await visit.say(texts.offerTake);
    await close(TalkPage);
    await visit.goOnAs('Omar Haddad');
    await close(OrderPage);
    await visit.press(find.textContaining(firstWords(texts)));
    // Half of an address, and the app is gone.
    await tester.enterText(find.byType(TextField).first, 'Omar');
    await close(OrderPage);
    await visit.press(find.textContaining(firstWords(texts)));
    await visit.say(texts.payFill);
    await button(payLabel(visit));
    await close(OrderPage);
    await visit.goOnAs('Nadia Selim');
    await close(OrderPage);
    await button(texts.orderSent);
    await close(OrderPage);
    await visit.goOnAs('Omar Haddad');
    await button(texts.orderRight);
    // The question is open, and the app is gone.
    await close(OrderPage);
    await button(texts.orderRight);
    await button(texts.sure);
    await close(OrderPage);
    await visit.press(
      find
          .descendant(
            of: find.byType(StarInput),
            matching: find.byType(IconButton),
          )
          .last,
    );
    await button(texts.reviewSend);
    await close(OrderPage);
    expect(closed, 12);
    expect(
      visit.demo.market.ledger.transfers.reversed.take(2).map((t) => t.kind),
      <String>['settle', 'pay'],
    );
    await visit.end();
  });
}
