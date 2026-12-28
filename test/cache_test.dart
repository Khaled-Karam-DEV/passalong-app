import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/local_cache.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/search_controller.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';

import 'test_fixtures.dart';

void main() {
  test('cache names include member id, show offline, cap at 30', () async {
    final temp = await Directory.systemTemp.createTemp('passalong_cache_');
    addTearDown(() => temp.delete(recursive: true));
    final cache = LocalCache(directoryProvider: () async => temp);
    var online = true;

    final api = Api(
      baseUrl: 'http://example.test',
      client: MockClient((http.Request request) async {
        if (request.url.path == '/api/sessions') {
          return jsonOk(sampleSessionMap(), status: 201);
        }
        if (!online) {
          throw http.ClientException('offline');
        }
        return jsonOk(sampleItemCardsMap());
      }),
    );

    final session = Session(
      api: api,
      tokenStore: MemoryTokenStore(),
      cache: cache,
    );
    final shop = Shop(api: api, session: session, cache: cache);
    final search = SearchState(shop: shop, useHomeCache: true);
    addTearDown(() {
      search.dispose();
      shop.dispose();
      session.dispose();
    });

    await session.signIn(email: 'nadia@example.test', password: 'password1234');
    await search.run(const SearchQuery());
    expect(search.items, hasLength(3));

    // Steps run in turn, so the write is done when this read is.
    expect(await cache.readHome(session.member!.id), isNotNull);
    final files = temp.listSync().map((FileSystemEntity e) => e.path).toList();
    expect(files.any((String p) => p.contains(session.member!.id)), isTrue);

    for (var i = 0; i < 35; i++) {
      await cache.writeItem(
        session.member!.id,
        Item.fromJson(sampleItemMap(id: 'item-$i')),
      );
    }
    expect(await cache.readItem(session.member!.id, 'item-34'), isNotNull);
    expect(await cache.readItem(session.member!.id, 'item-0'), isNull);

    online = false;
    final offlineSearch = SearchState(shop: shop, useHomeCache: true);
    addTearDown(offlineSearch.dispose);
    await offlineSearch.run(const SearchQuery());
    expect(offlineSearch.items, hasLength(3));
    expect(offlineSearch.offlineSince, isNotNull);

    // A write that is still under way must not survive the sign out.
    final memberId = session.member!.id;
    unawaited(cache.writeHome(memberId, sampleCards()));
    await session.signOut();
    expect(await cache.readHome(memberId), isNull);
    expect(
      await cache.readHome('11111111-1111-1111-1111-111111111111'),
      isNull,
    );
  });
}

ItemCards sampleCards() => ItemCards.fromJson(sampleItemCardsMap());
