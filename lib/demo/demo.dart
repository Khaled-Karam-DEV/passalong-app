import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:market/market.dart';
import 'package:path_provider/path_provider.dart';

import '../data/api.dart';
import '../data/local_cache.dart';
import '../data/outbox.dart' show newUuid;
import '../data/session.dart';
import '../data/shop.dart';
import '../data/token_store.dart';
import 'file_journal.dart';

/// The app without a server: the whole shop runs inside it.
class Demo {
  Demo._(this.market, this.tokens, AssetBundle bundle)
    : api = Api(
        // An address that can never exist. Nothing is sent to it.
        baseUrl: 'https://demo.invalid',
        isInside: true,
        client: MarketClient(
          market,
          loadPicture: (String name) async {
            final data = await bundle.load('assets/demo/photos/$name');
            return Uint8List.sublistView(data);
          },
        ),
      );

  static Future<Demo> open({
    AssetBundle? bundle,
    Journal? journal,
    TokenStore? tokens,
    DateTime Function()? clock,
  }) async {
    final from = bundle ?? rootBundle;
    final [people, items, deals, categories] = await Future.wait(
      <Future<String>>[
        for (final name in const <String>[
          'people',
          'items',
          'deals',
          'categories',
        ])
          from.loadString('assets/demo/$name.json'),
      ],
    );
    final market = await Market.open(
      DemoData.read(
        people: people,
        items: items,
        deals: deals,
        categories: categories,
      ),
      seed: newUuid(),
      // A browser has no files. There the demo lives until the page is closed.
      journal: journal ?? (kIsWeb ? MemoryJournal() : FileJournal()),
      clock: clock,
    );
    final store =
        tokens ??
        (kIsWeb
            ? MemoryTokenStore()
            : const SecureTokenStore(key: 'passalong.demo.token'));
    if (!market.goesOn) {
      // Nobody of an earlier demo is known here any more.
      try {
        await store.delete();
      } on Object {
        // Then the first request ends the old session.
      }
    }
    return Demo._(market, store, from);
  }

  final Market market;
  final TokenStore tokens;
  final Api api;

  /// The same phone can later have the app with a real server. What was seen
  /// and who was signed in here must never show up there.
  final LocalCache cache = LocalCache(directoryProvider: _folder);

  static Future<Directory> _folder() async {
    final all = await getApplicationSupportDirectory();
    return Directory('${all.path}/demo').create(recursive: true);
  }

  /// Lets one day pass: what is due then, happens.
  Future<void> letADayPass() async =>
      api.post('/api/demo/skip', body: const <String, Object?>{'hours': 24});

  /// What the staff would do about a problem.
  Future<void> decide(String orderId, {required bool forBuyer}) async =>
      api.post(
        '/api/demo/decide',
        body: <String, Object?>{
          'orderId': orderId,
          'decision': forBuyer ? 'all' : 'pay',
        },
      );

  Future<void> beginAgain(Session session, Shop shop) async {
    await session.signOut();
    await market.beginAgain(newUuid());
    shop.itemsMayHaveChanged();
  }
}
