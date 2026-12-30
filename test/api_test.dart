import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/main.dart';

import 'test_fixtures.dart';

void main() {
  group('Api', () {
    test('get decodes JSON and sends Authorization with token', () async {
      late http.Request captured;
      final client = MockClient((http.Request request) async {
        captured = request;
        return jsonOk(sampleRulesMap());
      });

      final api = Api(
        baseUrl: 'http://example.test/',
        client: client,
        token: 'secret-token',
      );
      final rules = await api.getRules();

      expect(rules.currency, 'USD');
      expect(captured.method, 'GET');
      expect(captured.url.toString(), 'http://example.test/api/rules');
      expect(captured.headers['Authorization'], 'Bearer secret-token');
      expect(captured.headers.containsKey('X-Passalong'), isFalse);
    });

    test('changes send X-Passalong and optional Idempotency-Key', () async {
      final seen = <http.Request>[];
      final client = MockClient((http.Request request) async {
        seen.add(request);
        return jsonOk(<String, Object?>{'ok': true});
      });

      final api = Api(baseUrl: 'http://example.test', client: client);
      await api.post(
        '/api/items',
        body: <String, Object?>{'price': 4000},
        idempotencyKey: 'key-123456',
      );
      await api.put('/api/items/1', body: <String, Object?>{'price': 3500});
      await api.delete('/api/items/1', idempotencyKey: 'del-456789');

      expect(seen, hasLength(3));
      expect(seen[0].method, 'POST');
      expect(seen[0].headers['X-Passalong'], '1');
      expect(seen[0].headers['Idempotency-Key'], 'key-123456');
      expect(seen[0].headers['Content-Type'], contains('application/json'));
      expect(jsonDecode(seen[0].body), <String, Object?>{'price': 4000});

      expect(seen[1].method, 'PUT');
      expect(seen[1].headers['X-Passalong'], '1');
      expect(seen[1].headers.containsKey('Idempotency-Key'), isFalse);

      expect(seen[2].method, 'DELETE');
      expect(seen[2].headers['X-Passalong'], '1');
      expect(seen[2].headers['Idempotency-Key'], 'del-456789');
    });

    test('uploadMultipart sends photo with progress and key', () async {
      late http.BaseRequest captured;
      final progressEvents = <double>[];
      final client = MockClient.streaming((
        http.BaseRequest request,
        http.ByteStream stream,
      ) async {
        captured = request;
        await stream.toBytes();
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode(jsonEncode(sampleItemMap()))),
          201,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });

      final api = Api(
        baseUrl: 'http://example.test',
        client: client,
        token: 'tok-abc',
      );
      final raw = await api.uploadMultipart(
        '/api/items/1/photos',
        fieldName: 'photo',
        bytes: <int>[1, 2, 3, 4, 5],
        filename: 'kettle.jpg',
        idempotencyKey: 'photo-key-1234',
        onProgress: progressEvents.add,
      );

      expect(raw, isA<Map<String, Object?>>());
      expect(captured.headers['X-Passalong'], '1');
      expect(captured.headers['Idempotency-Key'], 'photo-key-1234');
      expect(captured.headers['Authorization'], 'Bearer tok-abc');
      expect(progressEvents, isNotEmpty);
      expect(progressEvents.last, 1.0);
    });

    test('parses problem shape with fields and retryAfter', () async {
      var call = 0;
      final client = MockClient((http.Request request) async {
        call++;
        if (call == 1) {
          return jsonProblem(
            400,
            'invalid',
            fields: <String, String>{'title': 'too_long', 'price': 'missing'},
          );
        }
        return http.Response(
          jsonEncode(<String, Object?>{'status': 429, 'code': 'too_many'}),
          429,
          headers: <String, String>{
            'content-type': 'application/problem+json',
            'Retry-After': '12',
          },
        );
      });

      final api = Api(baseUrl: 'http://example.test', client: client);
      await expectLater(
        () => api.post('/api/items', body: <String, Object?>{}),
        throwsA(
          isA<ApiProblem>()
              .having((ApiProblem p) => p.status, 'status', 400)
              .having((ApiProblem p) => p.code, 'code', 'invalid')
              .having((ApiProblem p) => p.fields, 'fields', <String, String>{
                'title': 'too_long',
                'price': 'missing',
              }),
        ),
      );
      await expectLater(
        () => api.get('/api/health'),
        throwsA(
          isA<ApiProblem>()
              .having((ApiProblem p) => p.code, 'code', 'too_many')
              .having((ApiProblem p) => p.retryAfter, 'retryAfter', 12),
        ),
      );
    });

    test('invokes onUnauthorized on 401 with token', () async {
      var fired = 0;
      final client = MockClient((http.Request request) async {
        return jsonProblem(401, 'not_signed_in');
      });

      final api = Api(
        baseUrl: 'http://example.test',
        client: client,
        token: 'tok-expired',
        onUnauthorized: (_) => fired++,
      );
      await expectLater(() => api.get('/api/me'), throwsA(isA<ApiProblem>()));
      expect(fired, 1);
    });

    test('maps network, timeout, and broken JSON to unavailable', () async {
      var call = 0;
      final client = MockClient((http.Request request) async {
        call++;
        if (call == 1) {
          throw http.ClientException('network down');
        }
        if (call == 2) {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          return http.Response('{"status":"here"}', 200);
        }
        return http.Response('{broken', 200);
      });

      final api = Api(
        baseUrl: 'http://example.test',
        client: client,
        timeout: const Duration(milliseconds: 15),
      );
      for (var i = 0; i < 3; i++) {
        await expectLater(
          () => api.get('/api/health'),
          throwsA(
            isA<ApiProblem>().having(
              (ApiProblem p) => p.code,
              'code',
              'unavailable',
            ),
          ),
        );
      }
    });
  });

  group('Rules.fromJson', () {
    test('allows unknown extra field and rejects wrong types', () {
      final extra = sampleRulesMap()..['unknown'] = 1;
      expect(Rules.fromJson(extra).currency, 'USD');

      final wrongCurrency = sampleRulesMap()..['currency'] = 'usd';
      expect(() => Rules.fromJson(wrongCurrency), throwsFormatException);
    });
  });

  group('Release server URL and upload timeout', () {
    test('release mode rejects missing or cleartext http server URL', () {
      expect(
        () => resolveServerUrl(configured: '', releaseMode: true),
        throwsStateError,
      );
      expect(() => Api(releaseMode: true), throwsStateError);
      expect(
        () => Api(baseUrl: 'http://example.test', releaseMode: true),
        throwsArgumentError,
      );
      final ok = Api(baseUrl: 'https://example.test/', releaseMode: true);
      expect(ok.baseUrl, 'https://example.test');
      expect(
        resolveServerUrl(configured: '', releaseMode: false),
        debugDefaultServerUrl,
      );
    });

    testWidgets('ServerConfigErrorApp shows missing server address clearly', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const ServerConfigErrorApp(
          message: 'PASSALONG_SERVER must be set to an https:// URL.',
        ),
      );
      expect(find.text('Server address missing'), findsOneWidget);
      expect(find.textContaining('PASSALONG_SERVER'), findsOneWidget);
    });

    testWidgets('a phone in Arabic reads it in Arabic', (tester) async {
      tester.platformDispatcher.localesTestValue = const <Locale>[Locale('ar')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await tester.pumpWidget(
        const ServerConfigErrorApp(message: 'PASSALONG_SERVER is wrong.'),
      );
      final title = find.text(lookupTexts(const Locale('ar')).serverMissing);
      expect(title, findsOneWidget);
      expect(Directionality.of(tester.element(title)), TextDirection.rtl);
      // The sentence for the builder stays English, and reads like it.
      expect(find.text('PASSALONG_SERVER is wrong.'), findsOneWidget);
    });

    test(
      'uploadMultipart uses uploadTimeout instead of short timeout',
      () async {
        final client = MockClient.streaming((
          http.BaseRequest request,
          http.ByteStream stream,
        ) async {
          await stream.toBytes();
          await Future<void>.delayed(const Duration(milliseconds: 35));
          return http.StreamedResponse(
            Stream<List<int>>.value(utf8.encode(jsonEncode(sampleItemMap()))),
            201,
            headers: <String, String>{'content-type': 'application/json'},
          );
        });
        final api = Api(
          baseUrl: 'http://example.test',
          client: client,
          timeout: const Duration(milliseconds: 10),
          uploadTimeout: const Duration(milliseconds: 300),
        );
        final raw = await api.uploadMultipart(
          '/api/items/1/photos',
          fieldName: 'photo',
          bytes: <int>[1, 2, 3],
          filename: 'kettle.jpg',
          idempotencyKey: 'key-upload-timeout',
        );
        expect(raw, isA<Map<String, Object?>>());
      },
    );
  });
}
