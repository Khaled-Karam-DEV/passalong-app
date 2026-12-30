import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/deals.dart';
import 'package:passalong/data/local_cache.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/data/waiting_message.dart';

import 'deal_fixtures.dart';
import 'test_fixtures.dart';

Future<void> _waitUntil(bool Function() done, {int maxTurns = 100}) async {
  for (var i = 0; i < maxTurns && !done(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(done(), isTrue);
}

/// Keeping who was here last takes time, and [meanwhile] things happen.
class _SlowCache extends MemoryCache {
  Future<void> Function()? meanwhile;

  @override
  Future<void> writeLastMemberId(String memberId) async {
    await meanwhile?.call();
    await super.writeLastMemberId(memberId);
  }
}

void main() {
  test('401 anywhere ends the session once and asks to sign in once', () async {
    final store = MemoryTokenStore();
    var reject = false;
    final api = Api(
      baseUrl: 'http://example.test',
      client: MockClient((http.Request request) async {
        if (request.url.path == '/api/sessions') {
          return jsonOk(sampleSessionMap(token: 'live-token'), status: 201);
        }
        if (reject) {
          return jsonProblem(401, 'not_signed_in');
        }
        return jsonOk(sampleMeMap());
      }),
    );

    final session = Session(api: api, tokenStore: store);
    addTearDown(session.dispose);

    await session.signIn(email: 'nadia@example.test', password: 'password1234');
    expect(session.isSignedIn, isTrue);
    expect(await store.read(), 'live-token');

    var prompts = 0;
    session.addListener(() {
      if (session.needsSignIn) {
        prompts++;
        session.consumeSignInPrompt();
      }
    });

    reject = true;
    await Future.wait(<Future<void>>[
      api.get('/api/me').then((_) {}, onError: (Object _) {}),
      api.get('/api/me/items').then((_) {}, onError: (Object _) {}),
    ]);

    expect(session.isSignedIn, isFalse);
    expect(api.token, isNull);
    expect(await store.read(), isNull);
    expect(prompts, 1);
  });

  test('a late 401 for the old token leaves the new session alone', () async {
    var tokens = 0;
    final late = Completer<http.Response>();
    final api = Api(
      baseUrl: 'http://example.test',
      client: MockClient((http.Request request) async {
        if (request.url.path == '/api/sessions') {
          tokens++;
          return jsonOk(sampleSessionMap(token: 'token-$tokens'), status: 201);
        }
        return late.future;
      }),
    );
    final session = Session(api: api, tokenStore: MemoryTokenStore());
    addTearDown(session.dispose);

    await session.signIn(email: 'nadia@example.test', password: 'password1234');
    final slow = api.get('/api/me').then((_) {}, onError: (Object _) {});
    await session.signIn(email: 'nadia@example.test', password: 'password1234');
    late.complete(jsonProblem(401, 'not_signed_in'));
    await slow;

    expect(session.isSignedIn, isTrue);
    expect(api.token, 'token-2');
    expect(session.needsSignIn, isFalse);
  });

  test(
    'restore clears api token on offline, 503, and malformed failures',
    () async {
      for (final mode in <String>['offline', '503', 'malformed']) {
        final store = MemoryTokenStore('saved-token');
        String? publicAuth;
        final api = Api(
          baseUrl: 'http://example.test',
          client: MockClient((http.Request request) async {
            if (request.url.path == '/api/me') {
              if (mode == 'offline') {
                throw http.ClientException('offline');
              }
              if (mode == '503') {
                return jsonProblem(503, 'unavailable');
              }
              return http.Response('{"id":123}', 200);
            }
            if (request.url.path == '/api/items') {
              publicAuth = request.headers['Authorization'];
              return jsonOk(sampleItemCardsMap());
            }
            return jsonProblem(404, 'not_found');
          }),
        );
        final session = Session(api: api, tokenStore: store);
        addTearDown(session.dispose);

        await session.restore();
        expect(session.ready, isTrue, reason: mode);
        expect(session.isSignedIn, isFalse, reason: mode);
        expect(api.token, isNull, reason: mode);
        expect(await store.read(), 'saved-token', reason: mode);

        await api.get('/api/items');
        expect(publicAuth, isNull, reason: mode);
      }
    },
  );

  test(
    'restore on 401 wipes previous member home/items cache but keeps waiting',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('passalong_401_');
      addTearDown(() => tempDir.delete(recursive: true));
      final cache = LocalCache(directoryProvider: () async => tempDir);
      final store = MemoryTokenStore();
      var rejectMe = false;

      Api makeApi() => Api(
        baseUrl: 'http://example.test',
        client: MockClient((http.Request request) async {
          if (request.url.path == '/api/sessions') {
            return jsonOk(sampleSessionMap(token: 'revoked-tok'), status: 201);
          }
          if (request.url.path == '/api/me') {
            return rejectMe
                ? jsonProblem(401, 'not_signed_in')
                : jsonOk(sampleMeMap());
          }
          return jsonProblem(404, 'not_found');
        }),
      );

      final first = Session(api: makeApi(), tokenStore: store, cache: cache);
      addTearDown(first.dispose);
      final me = await first.signIn(
        email: 'nadia@example.test',
        password: 'password1234',
      );
      await cache.writeHome(me.id, ItemCards.fromJson(sampleItemCardsMap()));
      await cache.writeItem(me.id, Item.fromJson(sampleItemMap()));
      await cache.writeWaiting(me.id, <WaitingMessage>[
        const WaitingMessage(
          clientId: 'cid-1',
          talkId: talkId,
          body: 'Still waiting',
          state: WaitingState.waits,
        ),
      ]);

      rejectMe = true;
      final api2 = makeApi();
      final second = Session(api: api2, tokenStore: store, cache: cache);
      addTearDown(second.dispose);
      await second.restore();

      expect(second.ready, isTrue);
      expect(second.isSignedIn, isFalse);
      expect(api2.token, isNull);
      expect(await store.read(), isNull);
      expect(await cache.readHome(me.id), isNull);
      expect(
        await cache.readItem(me.id, '33333333-3333-3333-3333-333333333331'),
        isNull,
      );
      final kept = await cache.readWaiting(me.id);
      expect(kept.map((WaitingMessage m) => m.body), <String>['Still waiting']);
    },
  );

  test(
    '401 keeps waiting messages hidden from another user until owner returns',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('passalong_wait_');
      addTearDown(() => tempDir.delete(recursive: true));
      final cache = LocalCache(directoryProvider: () async => tempDir);
      final store = MemoryTokenStore();
      final server = FakeServer();
      final userA = sampleMeMap(
        id: '11111111-1111-1111-1111-111111111111',
        name: 'Nadia',
      );
      final userB = sampleMeMap(
        id: '22222222-2222-2222-2222-222222222222',
        name: 'Omar',
      );
      var currentUser = userA;
      var expireNext = false;

      server.answers['POST /api/sessions'] = (_) => jsonOk(<String, Object?>{
        'token': 'tok-${currentUser['name']}',
        'member': currentUser,
      }, status: 201);
      server.answers['GET /api/me'] = (_) =>
          expireNext ? jsonProblem(401, 'not_signed_in') : jsonOk(currentUser);
      server.answers['POST /api/talks/$talkId/messages'] = (_) =>
          jsonOk(messageJson(101, body: 'Keep me', mine: true), status: 201);

      final api = Api(baseUrl: 'http://example.test', client: server.client);
      final session = Session(api: api, tokenStore: store, cache: cache);
      final shop = Shop(api: api, session: session, cache: cache);
      final deals = Deals(shop: shop)..setInFront(false);
      addTearDown(() => endDeals(deals));

      await session.signIn(email: 'a@example.test', password: 'password1234');
      server.offline = true;
      deals.outbox.say(talkId, 'Keep me');
      await _waitUntil(
        () => deals.outbox.forTalk(talkId).single.state == WaitingState.waits,
      );
      await _untilWaiting(cache, userA['id']! as String);

      // Token expires: waiting message stays on disk, cleared from memory.
      server.offline = false;
      expireNext = true;
      await api.get('/api/me').then((_) {}, onError: (Object _) {});
      expect(session.isSignedIn, isFalse);
      expect(deals.outbox.forTalk(talkId), isEmpty);
      expect(await cache.readWaiting(userA['id']! as String), hasLength(1));

      // Another person signs in and never sees or sends User A's message.
      expireNext = false;
      currentUser = userB;
      await session.signIn(email: 'b@example.test', password: 'password1234');
      await deals.outbox.deliver();
      expect(deals.outbox.forTalk(talkId), isEmpty);
      expect(server.askedFor('POST', '/api/talks/$talkId/messages'), isEmpty);

      // User A signs back in and the waiting message is delivered.
      currentUser = userA;
      await session.signIn(email: 'a@example.test', password: 'password1234');
      await _waitUntil(
        () => server.askedFor('POST', '/api/talks/$talkId/messages').isNotEmpty,
      );
      await _waitUntil(() => deals.outbox.forTalk(talkId).isEmpty);
      // Waits for the last writing, before the folder goes.
      await cache.readWaiting(userA['id']! as String);
    },
  );

  test('a late answer does not bring back the person before', () async {
    final server = FakeServer();
    var person = sampleMeMap(id: messageId(1), name: 'Nadia');
    server.answers['POST /api/sessions'] = (_) => jsonOk(<String, Object?>{
      'token': 'tok-${person['name']}',
      'member': person,
    }, status: 201);
    final late = Completer<http.Response>();
    server.answers['PUT /api/me'] = (_) => late.future;
    final session = Session(
      api: Api(baseUrl: 'http://example.test', client: server.client),
      tokenStore: MemoryTokenStore(),
    );
    addTearDown(session.dispose);
    await session.signIn(email: 'a@example.test', password: 'password1234');
    final changing = session.changeMe(
      name: 'Nadia S',
      town: 'Cairo',
      language: Language.en,
    );
    person = sampleMeMap(id: messageId(2), name: 'Omar');
    await session.signIn(email: 'b@example.test', password: 'password1234');
    late.complete(jsonOk(sampleMeMap(id: messageId(1), name: 'Nadia S')));
    await changing;
    expect(session.member?.name, 'Omar');
  });

  test('a waiting message never goes out as the next person', () async {
    final server = FakeServer();
    var person = sampleMeMap(id: messageId(1), name: 'Nadia');
    server.answers['POST /api/sessions'] = (_) => jsonOk(<String, Object?>{
      'token': 'tok-${person['name']}',
      'member': person,
    }, status: 201);
    server.answers['GET /api/me'] = (_) => jsonOk(person);
    final senders = <String?>[];
    server.answers['POST /api/talks/$talkId/messages'] =
        (http.Request request) {
          senders.add(request.headers['Authorization']);
          return jsonOk(messageJson(101, mine: true), status: 201);
        };
    final cache = _SlowCache();
    final api = Api(baseUrl: 'http://example.test', client: server.client);
    final session = Session(
      api: api,
      tokenStore: MemoryTokenStore(),
      cache: cache,
    );
    final deals = Deals(
      shop: Shop(api: api, session: session, cache: cache),
    )..setInFront(false);
    addTearDown(() => endDeals(deals));
    await session.signIn(email: 'a@example.test', password: 'password1234');
    server.offline = true;
    deals.outbox.say(talkId, 'From Nadia');
    await _waitUntil(
      () => deals.outbox.forTalk(talkId).single.state == WaitingState.waits,
    );
    server.offline = false;

    // The net is back in the moment in which Omar signs in.
    person = sampleMeMap(id: messageId(2), name: 'Omar');
    cache.meanwhile = () async {
      expect(session.member?.name, 'Nadia');
      await deals.outbox.deliver();
    };
    await session.signIn(email: 'b@example.test', password: 'password1234');
    expect(session.member?.name, 'Omar');
    expect(api.token, 'tok-Omar');
    expect(senders, <String>['Bearer tok-Nadia']);
  });

  test('opened without a net, the person is back when the net is', () async {
    final server = FakeServer()..offline = true;
    server.answers['GET /api/me'] = (_) => jsonOk(sampleMeMap(name: 'Nadia'));
    final api = Api(baseUrl: 'http://example.test', client: server.client);
    final session = Session(api: api, tokenStore: MemoryTokenStore('saved'));
    addTearDown(session.dispose);
    await session.restore();
    expect(session.isSignedIn, isFalse);
    expect(session.canRestoreAgain, isTrue);
    server.offline = false;
    await session.restore();
    expect(session.member!.name, 'Nadia');
    expect(session.canRestoreAgain, isFalse);
    await session.signOut();
    expect(session.canRestoreAgain, isFalse);
  });

  test('signOut offline forgets the token first and deletes cache', () async {
    final tempDir = await Directory.systemTemp.createTemp('passalong_signout_');
    addTearDown(() => tempDir.delete(recursive: true));

    final cache = LocalCache(directoryProvider: () async => tempDir);
    final store = MemoryTokenStore('saved-token');
    var serverSawToken = '';
    var deletedBeforeServerCall = false;

    final api = Api(
      baseUrl: 'http://example.test',
      client: MockClient((http.Request request) async {
        if (request.url.path == '/api/me') {
          return jsonOk(sampleMeMap());
        }
        if (request.url.path == '/api/sessions/current' &&
            request.method == 'DELETE') {
          serverSawToken = request.headers['Authorization'] ?? '';
          deletedBeforeServerCall = await store.read() == null;
          throw http.ClientException('offline');
        }
        return jsonProblem(404, 'not_found');
      }),
    );

    final session = Session(api: api, tokenStore: store, cache: cache);
    addTearDown(session.dispose);

    await session.restore();
    expect(session.member?.id, '11111111-1111-1111-1111-111111111111');

    final cards = ItemCards.fromJson(sampleItemCardsMap());
    await cache.writeHome(session.member!.id, cards);
    await cache.writeItem(session.member!.id, Item.fromJson(sampleItemMap()));
    await cache.writeWaiting(session.member!.id, <WaitingMessage>[
      const WaitingMessage(
        clientId: 'cid-signout',
        talkId: talkId,
        body: 'Delete me',
        state: WaitingState.waits,
      ),
    ]);
    expect(await cache.readHome(session.member!.id), isNotNull);

    await session.signOut();

    expect(session.isSignedIn, isFalse);
    expect(api.token, isNull);
    expect(await store.read(), isNull);
    expect(deletedBeforeServerCall, isTrue);
    expect(serverSawToken, 'Bearer saved-token');
    expect(
      await cache.readHome('11111111-1111-1111-1111-111111111111'),
      isNull,
    );
    expect(
      await cache.readItem(
        '11111111-1111-1111-1111-111111111111',
        '33333333-3333-3333-3333-333333333331',
      ),
      isNull,
    );
    expect(
      await cache.readWaiting('11111111-1111-1111-1111-111111111111'),
      isEmpty,
    );
  });

  test('demoSignIn stores token and sets member', () async {
    final store = MemoryTokenStore();
    final api = buildMockApi(demo: true);
    final session = Session(api: api, tokenStore: store);
    addTearDown(session.dispose);

    final me = await session.demoSignIn(DemoPersonKind.seller);
    expect(me.name, 'Nadia');
    expect(await store.read(), 'tok-123');
    expect(session.isSignedIn, isTrue);
  });
}

/// It is on the phone when the file is written, not when the page shows it.
Future<void> _untilWaiting(LocalCache cache, String memberId) async {
  for (var i = 0; i < 200; i++) {
    if ((await cache.readWaiting(memberId)).length == 1) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('nothing was kept on the phone');
}
