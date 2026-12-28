import 'package:flutter_test/flutter_test.dart';
import 'package:market/market.dart' show MemoryJournal;
import 'package:passalong/data/deals.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/talk_controller.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/demo/demo.dart';

import 'test_fixtures.dart';

String _id(int n) => '01900000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

void main() {
  /// The ids of the shop in the app do not grow with time, those of a server
  /// do. So this talk is held in the real demo.
  Future<
    ({
      TalkController talk,
      Future<void> Function(int from, int to) say,
      List<String> Function() bodies,
    })
  >
  open() async {
    var at = DateTime.utc(2026, 5, 4);
    final demo = await Demo.open(
      bundle: DiskFiles(),
      journal: MemoryJournal(),
      tokens: MemoryTokenStore(),
      clock: () => at,
    );
    final cache = MemoryCache();
    final session = Session(
      api: demo.api,
      tokenStore: demo.tokens,
      cache: cache,
    );
    final shop = Shop(api: demo.api, session: session, cache: cache);
    final deals = Deals(shop: shop)..setInFront(false);
    await session.demoSignIn(DemoPersonKind.buyer);
    final cards = ItemCards.fromJson(
      await demo.api.get(
        '/api/items',
        query: const <String, String>{'q': 'rattan mirror'},
      ),
    );
    final talk = await deals.openTalk(cards.items.first.id);
    final controller = TalkController(
      deals: deals,
      talkId: talk.id,
      isRead: () => false,
    );
    addTearDown(() {
      controller.dispose();
      deals.dispose();
      shop.dispose();
      session.dispose();
    });
    return (
      talk: controller,
      say: (int from, int to) async {
        for (var n = from; n < to; n++) {
          at = at.add(const Duration(minutes: 1));
          await demo.api.post(
            '/api/talks/${talk.id}/messages',
            body: <String, Object?>{'clientId': _id(n), 'body': 'm$n'},
          );
        }
      },
      bodies: () => controller.messages.map((Message m) => m.body).toList(),
    );
  }

  List<String> words(int from, int to) => <String>[
    for (var n = from; n < to; n++) 'm$n',
  ];

  test('a new message takes no older one away', () async {
    final it = await open();
    await it.say(0, 60);
    await it.talk.reload();
    await it.talk.older();
    await it.talk.older();
    expect(it.bodies(), words(0, 60));
    for (var n = 60; n < 66; n++) {
      await it.say(n, n + 1);
      await it.talk.reload();
      expect(it.bodies(), words(0, n + 1));
    }
  });

  test('more new ones than a page leave no hole that nobody sees', () async {
    final it = await open();
    await it.say(0, 30);
    await it.talk.reload();
    await it.talk.older();
    expect(it.bodies(), words(0, 30));
    await it.say(30, 70);
    await it.talk.reload();
    while (it.talk.hasOlder) {
      await it.talk.older();
    }
    expect(it.bodies(), words(0, 70));
  });
}
