import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/draft_controller.dart';
import 'package:passalong/data/local_cache.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/photo_picker.dart';
import 'package:passalong/data/search_controller.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';

import 'test_fixtures.dart';

void main() {
  test('search ignores a late answer from an earlier query', () async {
    final slowFirst = Completer<http.Response>();
    final api = Api(
      baseUrl: 'http://example.test',
      client: MockClient((http.Request request) async {
        final q = request.url.queryParameters['q'];
        if (q == 'kettle') {
          return slowFirst.future;
        }
        return jsonOk(
          sampleItemCardsMap(
            items: <Map<String, Object?>>[
              sampleItemCardMap(id: 'new-1', title: 'Lamp'),
            ],
          ),
        );
      }),
    );

    final temp = await Directory.systemTemp.createTemp('passalong_search_');
    addTearDown(() => temp.delete(recursive: true));
    final cache = LocalCache(directoryProvider: () async => temp);
    final session = Session(
      api: api,
      tokenStore: MemoryTokenStore(),
      cache: cache,
    );
    final shop = Shop(api: api, session: session, cache: cache);
    final state = SearchState(shop: shop);
    addTearDown(() {
      state.dispose();
      shop.dispose();
      session.dispose();
    });

    final firstRun = state.run(const SearchQuery(q: 'kettle'));
    await state.run(const SearchQuery(q: 'lamp'));
    expect(state.items.map((ItemCard c) => c.title), <String>['Lamp']);

    slowFirst.complete(
      jsonOk(
        sampleItemCardsMap(
          items: <Map<String, Object?>>[
            sampleItemCardMap(id: 'old-1', title: 'Old Kettle'),
          ],
        ),
      ),
    );
    await firstRun;

    expect(state.items.map((ItemCard c) => c.title), <String>['Lamp']);
  });

  test('draft saves in order with version and handles version_old', () async {
    final firstPut = Completer<http.Response>();
    final sentVersions = <int>[];
    final sentTitles = <String>[];
    var returnVersionOld = false;

    final api = Api(
      baseUrl: 'http://example.test',
      token: 'tok-1',
      client: MockClient((http.Request request) async {
        if (request.url.path == '/api/items/item-1' &&
            request.method == 'PUT') {
          final body = jsonDecode(request.body) as Map<String, Object?>;
          final ver = body['version']! as int;
          sentVersions.add(ver);
          sentTitles.add(body['title'] as String? ?? '');
          if (returnVersionOld) {
            return jsonProblem(409, 'version_old');
          }
          if (sentVersions.length == 1) {
            return firstPut.future;
          }
          return jsonOk(
            sampleItemMap(
              id: 'item-1',
              title: body['title'] as String? ?? '',
              state: 'draft',
              mine: true,
              version: ver + 1,
            ),
          );
        }
        if (request.url.path == '/api/items/item-1' &&
            request.method == 'GET') {
          return jsonOk(
            sampleItemMap(
              id: 'item-1',
              title: 'Server title',
              state: 'draft',
              mine: true,
              version: 9,
            ),
          );
        }
        return jsonProblem(404, 'not_found');
      }),
    );

    final temp = await Directory.systemTemp.createTemp('passalong_draft_');
    addTearDown(() => temp.delete(recursive: true));
    final cache = LocalCache(directoryProvider: () async => temp);
    final session = Session(
      api: api,
      tokenStore: MemoryTokenStore('tok-1'),
      cache: cache,
    );
    final shop = Shop(api: api, session: session, cache: cache);
    final initial = Item.fromJson(
      sampleItemMap(id: 'item-1', state: 'draft', mine: true, version: 1),
    );
    final draft = DraftController(
      shop: shop,
      initialItem: initial,
      autosaveDelay: const Duration(milliseconds: 20),
    );
    addTearDown(() {
      draft.dispose();
      shop.dispose();
      session.dispose();
    });

    draft.updateDraft(draft.draft.copyWith(title: 'First edit'));
    final flush1 = draft.flushSave();
    await Future<void>.delayed(const Duration(milliseconds: 5));

    draft.updateDraft(draft.draft.copyWith(title: 'Second edit'));
    firstPut.complete(
      jsonOk(
        sampleItemMap(
          id: 'item-1',
          title: 'First edit',
          state: 'draft',
          mine: true,
          version: 2,
        ),
      ),
    );
    await flush1;

    expect(sentVersions, <int>[1, 2]);
    expect(sentTitles, <String>['First edit', 'Second edit']);
    expect(draft.version, 3);
    expect(draft.status, SaveStatus.saved);

    returnVersionOld = true;
    draft.updateDraft(draft.draft.copyWith(title: 'Unsaved local text'));
    await draft.flushSave();

    expect(draft.status, SaveStatus.conflict);
    expect(draft.draft.title, 'Unsaved local text');

    returnVersionOld = false;
    expect(await draft.reloadVersion(), isTrue);
    expect(draft.version, 9);
    expect(draft.draft.title, 'Unsaved local text');
    expect(await draft.flushSave(), isTrue);
    expect(sentVersions.last, 9);
  });

  test('photo retry reuses the exact same Idempotency-Key', () async {
    final keys = <String>[];
    var attempts = 0;

    final api = Api(
      baseUrl: 'http://example.test',
      token: 'tok-1',
      client: MockClient.streaming((
        http.BaseRequest request,
        http.ByteStream stream,
      ) async {
        await stream.toBytes();
        keys.add(request.headers['Idempotency-Key'] ?? '');
        attempts++;
        if (attempts == 1) {
          return http.StreamedResponse(
            Stream<List<int>>.value(
              utf8.encode(
                jsonEncode(<String, Object?>{
                  'status': 503,
                  'code': 'unavailable',
                }),
              ),
            ),
            503,
          );
        }
        return http.StreamedResponse(
          Stream<List<int>>.value(
            utf8.encode(
              jsonEncode(
                sampleItemMap(
                  id: 'item-1',
                  state: 'draft',
                  mine: true,
                  version: 2,
                ),
              ),
            ),
          ),
          201,
        );
      }),
    );

    final temp = await Directory.systemTemp.createTemp('passalong_photo_');
    addTearDown(() => temp.delete(recursive: true));
    final cache = LocalCache(directoryProvider: () async => temp);
    final session = Session(
      api: api,
      tokenStore: MemoryTokenStore('tok-1'),
      cache: cache,
    );
    final shop = Shop(api: api, session: session, cache: cache);
    final draft = DraftController(
      shop: shop,
      initialItem: Item.fromJson(
        sampleItemMap(id: 'item-1', state: 'draft', mine: true, version: 1),
      ),
    );
    addTearDown(() {
      draft.dispose();
      shop.dispose();
      session.dispose();
    });

    await draft.addPhotos(<PickedPhoto>[FakePhotoPicker.fakeImage()]);
    expect(draft.uploads, hasLength(1));
    expect(draft.uploads.first.failed, isTrue);

    await draft.retryPhoto(draft.uploads.first.id);
    expect(draft.uploads, isEmpty);
    expect(keys, hasLength(2));
    expect(keys[0], isNotEmpty);
    expect(keys[1], keys[0]);
  });
}
