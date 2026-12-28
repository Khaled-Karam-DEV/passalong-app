import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:passalong/data/outbox.dart';
import 'package:passalong/data/talk_controller.dart';
import 'package:passalong/data/waiting_message.dart';

import 'deal_fixtures.dart';
import 'test_fixtures.dart';

Future<void> waitUntil(bool Function() done, {int maxTurns = 100}) async {
  for (var i = 0; i < maxTurns && !done(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(done(), isTrue);
}

const String messagesPath = '/api/talks/$talkId/messages';

/// The server keeps one message for one client id, like the real one.
void keepMessages(FakeServer server, Map<String, Json> kept) {
  server.answers['POST $messagesPath'] = (http.Request request) {
    final body = jsonDecode(request.body) as Json;
    final clientId = body['clientId']! as String;
    final message = kept.putIfAbsent(
      clientId,
      () => messageJson(
        100 + kept.length,
        body: body['body']! as String,
        mine: true,
        clientId: clientId,
      ),
    );
    return jsonOk(message, status: 201);
  };
}

class _DelayedWaitingCache extends MemoryCache {
  _DelayedWaitingCache(this.readGate);

  final Completer<void> readGate;
  final List<List<String>> writtenBodies = <List<String>>[];

  @override
  Future<List<WaitingMessage>> readWaiting(String memberId) async {
    await readGate.future;
    return super.readWaiting(memberId);
  }

  @override
  Future<void> writeWaiting(String memberId, List<WaitingMessage> all) async {
    writtenBodies.add(all.map((WaitingMessage m) => m.body).toList());
    await super.writeWaiting(memberId, all);
  }
}

void main() {
  test('new ids are random and have the right form', () {
    final form = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    final ids = List<String>.generate(200, (_) => newUuid());
    expect(ids.every(form.hasMatch), isTrue);
    expect(ids.toSet(), hasLength(200));
  });

  test(
    'without a signal it waits, survives a restart, and is there once',
    () async {
      final server = FakeServer();
      final kept = <String, Json>{};
      keepMessages(server, kept);
      final cache = MemoryCache();
      final before = await makeDeals(server, cache: cache);

      server.offline = true;
      before.outbox.say(talkId, 'First');
      before.outbox.say(talkId, 'Second');
      await waitUntil(
        () =>
            before.outbox.forTalk(talkId).length == 2 &&
            before.outbox
                .forTalk(talkId)
                .every((WaitingMessage w) => w.state == WaitingState.waits),
      );
      // The app is closed.
      endDeals(before);

      server.offline = false;
      final after = await makeDeals(server, cache: cache);
      addTearDown(() => endDeals(after));
      await waitUntil(
        () =>
            after.outbox.forTalk(talkId).isEmpty &&
            (cache.waiting.values.singleOrNull?.isEmpty ?? false),
      );
      expect(kept.values.map((Json m) => m['body']), <String>[
        'First',
        'Second',
      ]);
      expect(cache.waiting.values.single, isEmpty);
    },
  );

  test(
    'say during slow readWaiting delivers old first, keeps disk, queues as waits',
    () async {
      final server = FakeServer();
      final sentBodies = <String>[];
      final firstSend = Completer<http.Response>();
      server.answers['POST $messagesPath'] = (http.Request request) async {
        final body = jsonDecode(request.body) as Json;
        final text = body['body']! as String;
        sentBodies.add(text);
        if (sentBodies.length == 1) {
          return firstSend.future;
        }
        return jsonOk(
          messageJson(
            100 + sentBodies.length,
            body: text,
            mine: true,
            clientId: body['clientId']! as String,
          ),
          status: 201,
        );
      };

      final memberId = sampleMeMap()['id']! as String;
      final readGate = Completer<void>();
      final cache = _DelayedWaitingCache(readGate);
      cache.waiting[memberId] = <WaitingMessage>[
        const WaitingMessage(
          clientId: 'old-client-id',
          talkId: talkId,
          body: 'Old',
          state: WaitingState.waits,
        ),
      ];

      final deals = await makeDeals(server, cache: cache);
      addTearDown(() => endDeals(deals));

      // Write a new message before readWaiting finishes.
      deals.outbox.say(talkId, 'New');
      expect(deals.outbox.forTalk(talkId).single.state, WaitingState.waits);
      expect(cache.writtenBodies, isEmpty);
      expect(sentBodies, isEmpty);

      // Now readWaiting resolves: Old must merge before New and send first.
      readGate.complete();
      await waitUntil(() => sentBodies.length == 1);
      expect(sentBodies, <String>['Old']);
      expect(cache.writtenBodies.first, <String>['Old', 'New']);
      expect(
        deals.outbox.forTalk(talkId).map((WaitingMessage w) => w.state),
        <WaitingState>[WaitingState.sending, WaitingState.waits],
      );

      firstSend.complete(
        jsonOk(
          messageJson(101, body: 'Old', mine: true, clientId: 'old-client-id'),
          status: 201,
        ),
      );
      await waitUntil(() => deals.outbox.forTalk(talkId).isEmpty);
      expect(sentBodies, <String>['Old', 'New']);
    },
  );

  test(
    'when only the answer was lost, trying again makes no second one',
    () async {
      final server = FakeServer();
      final kept = <String, Json>{};
      keepMessages(server, kept);
      final good = server.answers['POST $messagesPath']!;
      var lost = false;
      server.answers['POST $messagesPath'] = (http.Request request) async {
        final answer = await good(request);
        if (!lost) {
          lost = true;
          throw http.ClientException('Cut in the middle');
        }
        return answer;
      };
      final deals = await makeDeals(server);
      addTearDown(() => endDeals(deals));
      deals.outbox.say(talkId, 'Only once');
      await waitUntil(
        () => deals.outbox.forTalk(talkId).single.state == WaitingState.waits,
      );

      await deals.outbox.deliver();
      expect(deals.outbox.forTalk(talkId), isEmpty);
      expect(server.askedFor('POST', messagesPath), hasLength(2));
      expect(kept, hasLength(1));
    },
  );

  test('a "no" from the server stays until the writer decides', () async {
    final server = FakeServer();
    server.answers['POST $messagesPath'] = (http.Request request) =>
        request.body.contains('Bad')
        ? jsonProblem(403, 'not_allowed')
        : jsonOk(messageJson(100, mine: true), status: 201);
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    deals.outbox
      ..say(talkId, 'Bad')
      ..say(talkId, 'Good');
    await waitUntil(
      () =>
          deals.outbox.forTalk(talkId).length == 1 &&
          deals.outbox.forTalk(talkId).single.state == WaitingState.refused,
    );
    final left = deals.outbox.forTalk(talkId).single;
    expect(left.body, 'Bad');
    // It does not go by itself.
    await deals.outbox.deliver();
    expect(server.askedFor('POST', messagesPath), hasLength(2));
    deals.outbox.letGo(left.clientId);
    expect(deals.outbox.forTalk(talkId), isEmpty);
  });

  test('nothing of one person goes out for the next one', () async {
    final server = FakeServer();
    keepMessages(server, <String, Json>{});
    final cache = MemoryCache();
    final deals = await makeDeals(server, cache: cache);
    addTearDown(() => endDeals(deals));
    server.offline = true;
    deals.outbox.say(talkId, 'Mine');
    await waitUntil(
      () => deals.outbox.forTalk(talkId).single.state == WaitingState.waits,
    );
    await deals.shop.session.signOut();
    server.offline = false;
    await deals.outbox.deliver();
    expect(deals.outbox.forTalk(talkId), isEmpty);
    expect(server.askedFor('POST', messagesPath), isEmpty);
    expect(cache.waiting, isEmpty);
  });

  test('an open talk loads again when the line says so', () async {
    final server = FakeServer();
    final deals = await makeDeals(server, live: true);
    final talk = TalkController(
      deals: deals,
      talkId: talkId,
      isRead: () => true,
    );
    addTearDown(() {
      talk.dispose();
      endDeals(deals);
    });
    await talk.reload();
    await waitUntil(
      () => server.askedFor('PUT', '/api/talks/$talkId/seen').isNotEmpty,
    );
    expect(talk.messages, hasLength(4));
    expect(talk.messages.first.id, messageId(1));
    // Seen up to the newest one of the other person.
    expect(
      server.askedFor('PUT', '/api/talks/$talkId/seen').last.body,
      contains(messageId(4)),
    );

    server.answers['GET $messagesPath'] = (_) => jsonOk(<String, Object?>{
      'messages': <Object?>[messageJson(5, body: 'New one'), messageJson(4)],
      'next': 'later',
    });
    server.tell(<String, Object?>{'kind': 'message', 'talkId': talkId});
    await waitUntil(() => talk.messages.length == 5);
    expect(talk.messages.last.body, 'New one');
  });
}
