import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/pages/sign_in_page.dart';
import 'package:passalong/pages/talk_page.dart';
import 'package:passalong/parts/calm.dart';
import 'package:passalong/parts/item_buyer.dart';

import 'visit.dart';
import 'walk.dart';

/// Rules that nobody sees until they are gone.
void main() {
  testWidgets('back at once keeps what was just written', (tester) async {
    final visit = await Visit.begin(tester);
    await visit.be('Nadia');
    await visit.openThing(thing);
    await visit.say(visit.texts.changeItem);
    await tester.pump(Calm.moment);
    await tester.enterText(
      find.widgetWithText(TextField, thing),
      'Round mirror, one scratch',
    );
    await tester.pump();
    // Long before it is saved by itself.
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    expect(find.byType(PutUpPage), findsNothing);
    expect(Walk(visit).thingCalled('Round mirror, one scratch'), isNotEmpty);
    await visit.end();
  });

  testWidgets('signed in on the own thing, nobody offers to buy it', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    await visit.openThing(thing);
    await visit.say(visit.texts.buySayPrice);
    expect(find.byType(SignInPage), findsOneWidget);
    await visit.press(find.textContaining('Nadia'));
    expect(find.byType(ItemPage), findsOneWidget);
    expect(find.byType(ItemBuyer), findsNothing);
    expect(find.text(visit.texts.changeItem), findsOneWidget);
    await visit.end();
  });

  testWidgets('a talk under another page is not read', (tester) async {
    final visit = await Visit.begin(tester);
    final walk = Walk(visit);
    final texts = visit.texts;
    final talk = walk.talk();
    await visit.be('Nadia');
    await visit.say(texts.navTalks);
    await visit.press(find.textContaining(thing));
    await visit.say(texts.offerTake);
    await visit.say(texts.talkSeeOrder);
    expect(find.byType(OrderPage), findsOneWidget);
    expect(find.byType(TalkPage, skipOffstage: false), findsOneWidget);
    expect(walk.unread('seller'), 0);
    walk.says('buyer', talk, 'Is Friday good for you?');
    await tester.pumpAndSettle();
    expect(walk.unread('seller'), 1);
    await visit.back();
    expect(find.textContaining('Is Friday good for you?'), findsOneWidget);
    expect(walk.unread('seller'), 0);
    await visit.end();
  });
}
