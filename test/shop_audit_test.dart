import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/search_controller.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';

import 'test_fixtures.dart';

void main() {
  test(
    'Shop does not write User A draft into guest or User B cache after session change',
    () async {
      final gate = Completer<http.Response>();
      final userA = sampleMeMap(
        id: '11111111-1111-1111-1111-111111111111',
        name: 'Nadia',
      );
      final userB = sampleMeMap(
        id: '22222222-2222-2222-2222-222222222222',
        name: 'Omar',
      );
      var current = userA;
      final api = Api(
        baseUrl: 'http://example.test',
        client: MockClient((http.Request request) async {
          if (request.url.path == '/api/sessions') {
            return jsonOk(<String, Object?>{
              'token': 'tok-${current['name']}',
              'member': current,
            }, status: 201);
          }
          if (request.url.path == '/api/items/draft-a') {
            return gate.future;
          }
          if (request.url.path == '/api/sessions/current') {
            return http.Response('', 204);
          }
          return jsonProblem(404, 'not_found');
        }),
      );
      final cache = MemoryCache();
      final session = Session(
        api: api,
        tokenStore: MemoryTokenStore(),
        cache: cache,
      );
      final shop = Shop(api: api, session: session, cache: cache);
      addTearDown(() {
        shop.dispose();
        session.dispose();
      });

      await session.signIn(email: 'a@example.test', password: 'password1234');
      final loading = shop.getItem('draft-a');
      await session.signOut();
      current = userB;
      await session.signIn(email: 'b@example.test', password: 'password1234');

      gate.complete(
        jsonOk(sampleItemMap(id: 'draft-a', state: 'draft', mine: true)),
      );
      await loading;

      expect(await cache.readItem(null, 'draft-a'), isNull);
      expect(await cache.readItem(userB['id']! as String, 'draft-a'), isNull);
    },
  );

  test(
    'Shop.getItem maps non-bool saved field to ApiProblem unavailable',
    () async {
      final api = Api(
        baseUrl: 'http://example.test',
        client: MockClient(
          (_) async =>
              jsonOk(<String, Object?>{...sampleItemMap(), 'saved': 1}),
        ),
      );
      final cache = MemoryCache();
      final session = Session(
        api: api,
        tokenStore: MemoryTokenStore(),
        cache: cache,
      );
      final shop = Shop(api: api, session: session, cache: cache);
      addTearDown(() {
        shop.dispose();
        session.dispose();
      });

      await expectLater(
        () => shop.getItem('item-1'),
        throwsA(
          isA<ApiProblem>()
              .having((ApiProblem p) => p.status, 'status', 200)
              .having((ApiProblem p) => p.code, 'code', 'unavailable'),
        ),
      );
    },
  );

  test(
    'SearchState loadMore fromScroll stops after error and while offline',
    () async {
      var calls = 0;
      var failNext = false;
      final api = Api(
        baseUrl: 'http://example.test',
        client: MockClient((http.Request request) async {
          calls++;
          if (failNext) {
            throw http.ClientException('offline');
          }
          final cursor = request.url.queryParameters['cursor'];
          return jsonOk(
            sampleItemCardsMap(
              next: cursor == null ? 'p2' : '',
              items: <Map<String, Object?>>[
                sampleItemCardMap(
                  id: cursor == null ? 'i-1' : 'i-2',
                  title: cursor == null ? 'Kettle' : 'Lamp',
                ),
              ],
            ),
          );
        }),
      );
      final cache = MemoryCache();
      final session = Session(
        api: api,
        tokenStore: MemoryTokenStore(),
        cache: cache,
      );
      final shop = Shop(api: api, session: session, cache: cache);
      final state = SearchState(shop: shop, useHomeCache: true);
      addTearDown(() {
        state.dispose();
        shop.dispose();
        session.dispose();
      });

      await state.run(const SearchQuery());
      expect(calls, 1);

      failNext = true;
      await state.loadMore(fromScroll: true);
      expect(calls, 2);
      expect(state.loadMoreError, isNotNull);
      await state.loadMore(fromScroll: true);
      expect(calls, 2);

      final offlineState = SearchState(shop: shop, useHomeCache: true);
      addTearDown(offlineState.dispose);
      await offlineState.run(const SearchQuery());
      expect(offlineState.offlineSince, isNotNull);
      final beforeScroll = calls;
      await offlineState.loadMore(fromScroll: true);
      expect(calls, beforeScroll);

      failNext = false;
      await state.loadMore();
      expect(state.items, hasLength(2));
      expect(state.nextCursor, isNull);
    },
  );
}
