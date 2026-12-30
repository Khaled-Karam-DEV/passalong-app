import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/draft_controller.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/photo_picker.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';

import 'test_fixtures.dart';

http.StreamedResponse _streamOf(http.Response res) => http.StreamedResponse(
  Stream<List<int>>.value(res.bodyBytes),
  res.statusCode,
  headers: res.headers,
);

(Session, Shop) _makeShop(Api api) {
  final cache = MemoryCache();
  final session = Session(
    api: api,
    tokenStore: MemoryTokenStore('tok-1'),
    cache: cache,
  );
  final shop = Shop(api: api, session: session, cache: cache);
  addTearDown(() {
    shop.dispose();
    session.dispose();
  });
  return (session, shop);
}

void main() {
  test('resetForNewDraft ignores late photo upload completion', () async {
    final uploadGate = Completer<http.Response>();
    final api = Api(
      baseUrl: 'http://example.test',
      token: 'tok-1',
      client: MockClient.streaming((request, stream) async {
        await stream.toBytes();
        return _streamOf(await uploadGate.future);
      }),
    );
    final (_, shop) = _makeShop(api);
    final draft = DraftController(
      shop: shop,
      initialItem: Item.fromJson(
        sampleItemMap(id: 'item-a', state: 'draft', mine: true, version: 1),
      ),
    );
    addTearDown(draft.dispose);

    final adding = draft.addPhotos(<PickedPhoto>[FakePhotoPicker.fakeImage()]);
    await Future<void>.delayed(Duration.zero);
    expect(draft.hasActiveUploads, isTrue);

    draft.resetForNewDraft();
    expect(draft.item, isNull);
    expect(draft.uploads, isEmpty);

    uploadGate.complete(
      jsonOk(
        sampleItemMap(id: 'item-a', state: 'live', mine: true, version: 2),
        status: 201,
      ),
    );
    await adding;
    expect(draft.item, isNull);
    expect(draft.uploads, isEmpty);
  });

  test('publish waits for an active photo upload before publishing', () async {
    final uploadGate = Completer<http.Response>();
    final order = <String>[];
    final api = Api(
      baseUrl: 'http://example.test',
      token: 'tok-1',
      client: MockClient.streaming((request, stream) async {
        await stream.toBytes();
        if (request.url.path.endsWith('/photos')) {
          order.add('photo-start');
          final res = await uploadGate.future;
          order.add('photo-end');
          return _streamOf(res);
        }
        if (request.method == 'PUT') {
          order.add('put');
          return _streamOf(
            jsonOk(
              sampleItemMap(
                id: 'item-1',
                state: 'draft',
                mine: true,
                version: 3,
              ),
            ),
          );
        }
        order.add('publish');
        return _streamOf(
          jsonOk(
            sampleItemMap(id: 'item-1', state: 'live', mine: true, version: 4),
          ),
        );
      }),
    );
    final (_, shop) = _makeShop(api);
    final draft = DraftController(
      shop: shop,
      initialItem: Item.fromJson(
        sampleItemMap(id: 'item-1', state: 'draft', mine: true, version: 1),
      ),
    );
    addTearDown(draft.dispose);

    final uploading = draft.addPhotos(<PickedPhoto>[
      FakePhotoPicker.fakeImage(),
    ]);
    await Future<void>.delayed(Duration.zero);
    final publishing = draft.publish();
    await Future<void>.delayed(Duration.zero);
    expect(order, <String>['photo-start']);

    uploadGate.complete(
      jsonOk(
        sampleItemMap(id: 'item-1', state: 'draft', mine: true, version: 2),
        status: 201,
      ),
    );
    await uploading;
    final published = await publishing;
    expect(published?.state, ItemState.live);
    expect(order, <String>['photo-start', 'photo-end', 'put', 'publish']);
  });

  test(
    'DraftController rejects photos larger than photoBytesMax without upload',
    () async {
      var uploaded = 0;
      final api = Api(
        baseUrl: 'http://example.test',
        token: 'tok-1',
        client: MockClient((http.Request request) async {
          if (request.url.path == '/api/rules') {
            return jsonOk(<String, Object?>{
              ...sampleRulesMap(),
              'photoBytesMax': 10,
            });
          }
          uploaded++;
          return jsonOk(sampleItemMap(), status: 201);
        }),
      );
      final (_, shop) = _makeShop(api);
      await shop.loadRules();
      final draft = DraftController(shop: shop);
      addTearDown(draft.dispose);

      await draft.addPhotos(<PickedPhoto>[
        PickedPhoto(bytes: Uint8List(16), filename: 'big.jpg'),
      ]);
      expect(uploaded, 0);
      expect(draft.lastProblem?.code, 'photo_too_large');
    },
  );

  test(
    'DraftController retries 0/429/5xx with same key+body, stops on 4xx',
    () async {
      final keys = <String>[];
      final bodies = <String>[];
      var mode = 'offline';
      final api = Api(
        baseUrl: 'http://example.test',
        token: 'tok-1',
        client: MockClient((http.Request request) async {
          keys.add(request.headers['Idempotency-Key'] ?? '');
          bodies.add(request.body);
          return switch (mode) {
            'offline' => throw http.ClientException('lost answer'),
            '429' => jsonProblem(429, 'too_many'),
            '503' => jsonProblem(503, 'unavailable'),
            '400' => jsonProblem(
              400,
              'invalid',
              fields: <String, String>{'price': 'too_small'},
            ),
            _ => jsonOk(
              sampleItemMap(id: 'draft-new', state: 'draft', mine: true),
              status: 201,
            ),
          };
        }),
      );
      final (_, shop) = _makeShop(api);
      final draft = DraftController(
        shop: shop,
        autosaveDelay: const Duration(milliseconds: 10),
        retryDelay: const Duration(milliseconds: 15),
      );
      addTearDown(draft.dispose);

      draft.updateDraft(const ItemDraft(title: 'Kettle', price: 10));
      await draft.flushSave();
      expect(draft.status, SaveStatus.retrying);

      mode = '429';
      await _until(() => keys.length >= 2);

      mode = '503';
      final before503 = keys.length;
      await _until(() => keys.length >= before503 + 2);
      expect(keys.toSet(), hasLength(1));
      expect(bodies.toSet(), hasLength(1));

      mode = '400';
      final tries = keys.length;
      draft.updateDraft(const ItemDraft(title: 'Kettle', price: 20));
      await draft.flushSave();
      expect(draft.status, SaveStatus.failed);
      // First the old text with its key, then the new one with its own.
      expect(keys, hasLength(tries + 2));
      expect(keys[tries], keys.first);
      expect(bodies[tries], bodies.first);
      expect(keys.last, isNot(keys.first));
      expect(bodies.last, isNot(bodies.first));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(keys, hasLength(tries + 2));

      mode = 'ok';
      draft.updateDraft(const ItemDraft(title: 'Kettle', price: 4000));
      expect(await draft.flushSave(), isTrue);
      expect(keys.toSet(), hasLength(3));
      expect(draft.status, SaveStatus.saved);
    },
  );

  group('the answer was lost, and then the text changed', () {
    /// A server that made the draft, but whose answers got lost at first. Like
    /// the real one, it refuses a key that comes again with another text.
    Future<(List<Map<String, Object?>>, DraftController)> write(
      http.Response? Function(Map<String, Object?> body)? refuses,
    ) async {
      final made = <String, (String, Map<String, Object?>)>{};
      var lost = true;
      final api = Api(
        baseUrl: 'http://example.test',
        token: 'tok-1',
        client: MockClient((http.Request request) async {
          final body = jsonDecode(request.body) as Map<String, Object?>;
          if (request.method == 'PUT') {
            final item = made.values.single.$2..addAll(body);
            item['version'] = (item['version']! as int) + 1;
            return jsonOk(item);
          }
          final key = request.headers['Idempotency-Key']!;
          final before = made[key];
          if (before != null && before.$1 != request.body) {
            return jsonProblem(422, 'key_reused');
          }
          final refusal = refuses?.call(body);
          if (refusal == null) {
            made[key] ??= (
              request.body,
              <String, Object?>{
                ...sampleItemMap(
                  id: 'draft-${made.length + 1}',
                  title: body['title']! as String,
                  state: 'draft',
                  mine: true,
                  version: 1,
                ),
              },
            );
          }
          if (lost) {
            throw http.ClientException('lost answer');
          }
          return refusal ?? jsonOk(made[key]!.$2, status: 201);
        }),
      );
      final (_, shop) = _makeShop(api);
      final draft = DraftController(
        shop: shop,
        retryDelay: const Duration(hours: 1),
      );
      addTearDown(draft.dispose);
      draft.updateDraft(const ItemDraft(title: 'Kettle', price: 10));
      expect(await draft.flushSave(), isFalse);
      expect(draft.status, SaveStatus.retrying);

      lost = false;
      draft.updateDraft(const ItemDraft(title: 'Brass kettle', price: 10));
      expect(await draft.flushSave(), isTrue);
      expect(draft.status, SaveStatus.saved);
      return (
        <Map<String, Object?>>[for (final one in made.values) one.$2],
        draft,
      );
    }

    test('there is one draft, with the new text', () async {
      final (made, draft) = await write(null);
      expect(made, hasLength(1));
      expect(made.single['title'], 'Brass kettle');
      expect(draft.item?.title, 'Brass kettle');
    });

    test('the next thing begins without the text of the lost one', () async {
      final sent = <Object?>[];
      var lost = true;
      final api = Api(
        baseUrl: 'http://example.test',
        token: 'tok-1',
        client: MockClient((http.Request request) async {
          sent.add((jsonDecode(request.body) as Map<String, Object?>)['title']);
          return lost
              ? throw http.ClientException('lost answer')
              : jsonOk(sampleItemMap(state: 'draft', mine: true), status: 201);
        }),
      );
      final (_, shop) = _makeShop(api);
      final draft = DraftController(
        shop: shop,
        retryDelay: const Duration(hours: 1),
      );
      addTearDown(draft.dispose);
      draft.updateDraft(const ItemDraft(title: 'Kettle'));
      await draft.flushSave();
      lost = false;
      draft
        ..resetForNewDraft()
        ..updateDraft(const ItemDraft(title: 'Lamp'));
      expect(await draft.flushSave(), isTrue);
      expect(sent, <String>['Kettle', 'Lamp']);
    });

    test('a refusal of the old text does not stop the new one', () async {
      final (made, draft) = await write(
        (body) => body['title'] == 'Kettle'
            ? jsonProblem(
                400,
                'invalid',
                fields: <String, String>{'title': 'x'},
              )
            : null,
      );
      expect(made, hasLength(1));
      expect(draft.item?.title, 'Brass kettle');
      expect(draft.fieldErrors, isEmpty);
    });
  });

  test(
    'DraftController serializes photo uploads and edits to avoid version_old',
    () async {
      final photoGate = Completer<http.Response>();
      var serverVersion = 1;
      final putVersions = <int>[];
      final api = Api(
        baseUrl: 'http://example.test',
        token: 'tok-1',
        client: MockClient.streaming((request, stream) async {
          final bytes = await stream.toBytes();
          if (request.url.path.endsWith('/photos')) {
            return _streamOf(await photoGate.future);
          }
          final map = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
          final sent = map['version']! as int;
          putVersions.add(sent);
          if (sent != serverVersion) {
            return _streamOf(jsonProblem(409, 'version_old'));
          }
          serverVersion++;
          return _streamOf(
            jsonOk(
              sampleItemMap(
                id: 'item-1',
                title: map['title'] as String? ?? '',
                state: 'draft',
                mine: true,
                version: serverVersion,
              ),
            ),
          );
        }),
      );
      final (_, shop) = _makeShop(api);
      final draft = DraftController(
        shop: shop,
        initialItem: Item.fromJson(
          sampleItemMap(id: 'item-1', state: 'draft', mine: true, version: 1),
        ),
      );
      addTearDown(draft.dispose);

      final uploading = draft.addPhotos(<PickedPhoto>[
        FakePhotoPicker.fakeImage(),
      ]);
      await Future<void>.delayed(Duration.zero);
      draft.updateDraft(draft.draft.copyWith(title: 'Edited during upload'));
      final saving = draft.flushSave();

      serverVersion = 2;
      photoGate.complete(
        jsonOk(
          sampleItemMap(id: 'item-1', state: 'draft', mine: true, version: 2),
          status: 201,
        ),
      );
      await uploading;
      expect(await saving, isTrue);
      expect(putVersions, <int>[2]);
      expect(draft.status, SaveStatus.saved);
    },
  );
}

Future<void> _until(bool Function() check) async {
  for (var i = 0; i < 300 && !check(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(check(), isTrue);
}
