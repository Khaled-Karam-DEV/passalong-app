import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/live_line.dart';

import 'deal_fixtures.dart';
import 'test_fixtures.dart';

Future<void> waitUntil(bool Function() done, {int maxTurns = 200}) async {
  for (var i = 0; i < maxTurns && !done(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(done(), isTrue);
}

void main() {
  test('reads events that are cut anywhere, and skips what is no event', () {
    const text =
        ': still here\n\nevent: change\r\ndata: {"kind":"news"}\r\n\r\n'
        'data: a\ndata: b\n\n';
    for (var size = 1; size < text.length; size++) {
      final heard = <String>[];
      final reader = EventReader(heard.add);
      for (var at = 0; at < text.length; at += size) {
        final end = at + size > text.length ? text.length : at + size;
        reader.add(text.substring(at, end));
      }
      expect(heard, <String>['{"kind":"news"}', 'a\nb'], reason: 'size $size');
    }
  });

  test('waits longer after every failure, up to about a minute', () {
    expect(waitBefore(1, 0.5), const Duration(seconds: 1));
    expect(waitBefore(4, 0.5), const Duration(seconds: 8));
    expect(waitBefore(50, 1), const Duration(seconds: 75));
  });

  test('says "again" when it opens, and what the server says after', () async {
    final server = FakeServer()..liveAnswers = true;
    final heard = <String>[];
    final opened = Completer<void>();
    final gotMessage = Completer<void>();
    final line = LiveLine(
      api: Api(baseUrl: 'http://example.test', client: server.client),
      onNews: (LiveNews news) {
        heard.add('${news.kind} ${news.talkId}');
        if (!opened.isCompleted) {
          opened.complete();
        } else if (!gotMessage.isCompleted) {
          gotMessage.complete();
        }
      },
      random: Random(0),
    )..open();
    await opened.future;
    server.tell(<String, Object?>{'kind': 'message', 'talkId': talkId});
    server.lines.last.add(utf8.encode('data: not json\n\n'));
    await gotMessage.future;
    expect(heard, <String>['again null', 'message $talkId']);

    line.close();
    await waitUntil(() => !server.lines.last.hasListener);
  });

  test('a line that ends or falls silent is opened again', () async {
    final server = FakeServer()..liveAnswers = true;
    var opens = 0;
    final secondOpen = Completer<void>();
    final line = LiveLine(
      api: Api(baseUrl: 'http://example.test', client: server.client),
      onNews: (LiveNews news) {
        if (news.kind == 'again') {
          opens++;
          if (opens == 2 && !secondOpen.isCompleted) {
            secondOpen.complete();
          }
        }
      },
      silence: const Duration(milliseconds: 25),
      random: Random(0),
      backoff: (_, _) => const Duration(milliseconds: 10),
    )..open();
    addTearDown(line.close);
    await secondOpen.future;
    expect(server.lines.length, greaterThanOrEqualTo(2));
    expect(server.lines.first.hasListener, isFalse);
  });

  test('a session that is over ends the line for good', () async {
    final server = FakeServer();
    server.answers['GET /api/me/live'] = (_) =>
        jsonProblem(401, 'not_signed_in');
    var asked = 0;
    final unauthorized = Completer<void>();
    final api = Api(
      baseUrl: 'http://example.test',
      client: server.client,
      token: 'old',
      onUnauthorized: (_) {
        asked++;
        if (!unauthorized.isCompleted) {
          unauthorized.complete();
        }
      },
    );
    final line = LiveLine(api: api, onNews: (_) {}, random: Random(0))..open();
    await unauthorized.future;
    await waitUntil(() => !line.isOpen);
    expect(asked, 1);
  });
}
