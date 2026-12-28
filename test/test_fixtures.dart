import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/local_cache.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/photo_picker.dart';
import 'package:passalong/data/waiting_message.dart';

Map<String, Object?> sampleRulesMap({bool demo = false}) => <String, Object?>{
  'currency': 'USD',
  'demo': demo,
  'priceMin': 100,
  'priceMax': 500000,
  'offerLowestPercent': 60,
  'feePercent': 5,
  'feeFixed': 50,
  'photosMax': 8,
  'photoBytesMax': 5242880,
  'titleMax': 80,
  'descriptionMax': 2000,
  'messageMax': 1000,
};

Map<String, Object?> sampleMeMap({
  String id = '11111111-1111-1111-1111-111111111111',
  String name = 'Nadia',
  String town = 'Bristol',
}) => <String, Object?>{
  'id': id,
  'email': 'nadia@example.test',
  'name': name,
  'town': town,
  'language': 'en',
  'role': 'member',
};

Map<String, Object?> sampleSessionMap({String token = 'tok-123'}) =>
    <String, Object?>{'token': token, 'member': sampleMeMap()};

Map<String, Object?> sampleCategoriesMap() => <String, Object?>{
  'categories': <Object?>[
    <String, Object?>{
      'slug': 'kitchen',
      'names': <String, Object?>{'en': 'Kitchen', 'ar': 'المطبخ'},
      'details': <Object?>[
        <String, Object?>{
          'key': 'material',
          'names': <String, Object?>{'en': 'Material', 'ar': 'الخامة'},
          'kind': 'choice',
          'choices': <Object?>[
            <String, Object?>{
              'key': 'brass',
              'names': <String, Object?>{'en': 'Brass', 'ar': 'نحاس'},
            },
            <String, Object?>{
              'key': 'steel',
              'names': <String, Object?>{'en': 'Steel', 'ar': 'فولاذ'},
            },
          ],
        },
        <String, Object?>{
          'key': 'year',
          'names': <String, Object?>{'en': 'Year', 'ar': 'السنة'},
          'kind': 'number',
        },
      ],
    },
    <String, Object?>{
      'slug': 'books',
      'names': <String, Object?>{'en': 'Books', 'ar': 'الكتب'},
      'details': <Object?>[],
    },
  ],
};

Map<String, Object?> samplePhotoMap({
  String id = '22222222-2222-2222-2222-222222222222',
  int width = 800,
  int height = 600,
}) => <String, Object?>{'id': id, 'width': width, 'height': height};

Map<String, Object?> sampleItemCardMap({
  String id = '33333333-3333-3333-3333-333333333333',
  String title = 'Brass kettle',
  int price = 4000,
  String condition = 'good',
  String category = 'kitchen',
  String state = 'live',
  String town = 'Bristol',
  Map<String, Object?>? photo,
}) => <String, Object?>{
  'id': id,
  'title': title,
  'price': price,
  'condition': condition,
  'category': category,
  'state': state,
  'town': town,
  'publishedAt': '2026-01-15T10:00:00Z',
  'photo': ?photo,
};

Map<String, Object?> sampleItemCardsMap({
  List<Map<String, Object?>>? items,
  String? next,
  bool similar = false,
}) => <String, Object?>{
  'items':
      items ??
      <Map<String, Object?>>[
        sampleItemCardMap(
          id: '33333333-3333-3333-3333-333333333331',
          title: 'Brass kettle',
          price: 4000,
          photo: samplePhotoMap(width: 800, height: 600),
        ),
        sampleItemCardMap(
          id: '33333333-3333-3333-3333-333333333332',
          title: 'Wool blanket',
          price: 2550,
          photo: samplePhotoMap(
            id: '22222222-2222-2222-2222-222222222223',
            width: 600,
            height: 900,
          ),
        ),
        sampleItemCardMap(
          id: '33333333-3333-3333-3333-333333333333',
          title: 'Cast iron pan',
          price: 1800,
          photo: samplePhotoMap(
            id: '22222222-2222-2222-2222-222222222224',
            width: 800,
            height: 800,
          ),
        ),
      ],
  'next': ?next,
  'similar': similar,
};

Map<String, Object?> sampleItemMap({
  String id = '33333333-3333-3333-3333-333333333331',
  String title = 'Brass kettle',
  String description = 'Clean inside, whistles well.',
  String? category = 'kitchen',
  String? condition = 'good',
  int? price = 4000,
  int postage = 450,
  String state = 'live',
  bool mine = false,
  int version = 1,
  List<Map<String, Object?>>? photos,
}) => <String, Object?>{
  'id': id,
  'seller': <String, Object?>{
    'id': '11111111-1111-1111-1111-111111111111',
    'name': 'Nadia',
    'town': 'Bristol',
  },
  'title': title,
  'description': description,
  'category': ?category,
  'condition': ?condition,
  'details': <String, Object?>{'material': 'brass', 'year': '1998'},
  'price': ?price,
  'postage': postage,
  'state': state,
  'mine': mine,
  'version': version,
  'createdAt': '2026-01-10T09:00:00Z',
  'publishedAt': '2026-01-15T10:00:00Z',
  'photos':
      photos ??
      <Map<String, Object?>>[
        samplePhotoMap(id: '22222222-2222-2222-2222-222222222221'),
        samplePhotoMap(id: '22222222-2222-2222-2222-222222222222'),
      ],
  'owners': <Object?>[
    <String, Object?>{
      'name': 'Tariq',
      'town': 'Bath',
      'since': '2024-04-01T00:00:00Z',
    },
    <String, Object?>{
      'name': 'Nadia',
      'town': 'Bristol',
      'since': '2025-11-01T00:00:00Z',
    },
  ],
};

Map<String, Object?> sampleDemoPeopleMap() => <String, Object?>{
  'people': <Object?>[
    <String, Object?>{'person': 'buyer', 'name': 'Sam', 'town': 'Leeds'},
    <String, Object?>{'person': 'seller', 'name': 'Nadia', 'town': 'Bristol'},
  ],
};

http.Response jsonOk(Object? body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: <String, String>{'content-type': 'application/json'},
);

http.Response jsonProblem(
  int status,
  String code, {
  Map<String, String>? fields,
  int? retryAfter,
}) => http.Response(
  jsonEncode(<String, Object?>{
    'status': status,
    'code': code,
    'fields': ?fields,
    'retryAfter': ?retryAfter,
  }),
  status,
  headers: <String, String>{'content-type': 'application/problem+json'},
);

Api buildMockApi({
  bool demo = false,
  bool signedIn = false,
  Map<String, Object?>? itemOverride,
  Map<String, Object?>? cardsOverride,
}) {
  return Api(
    baseUrl: 'http://example.test',
    token: signedIn ? 'tok-123' : null,
    client: MockClient((http.Request request) async {
      final path = request.url.path;
      if (path == '/api/rules') return jsonOk(sampleRulesMap(demo: demo));
      if (path == '/api/categories') return jsonOk(sampleCategoriesMap());
      if (path == '/api/me') {
        return signedIn
            ? jsonOk(sampleMeMap())
            : jsonProblem(401, 'not_signed_in');
      }
      if (path == '/api/demo/people') return jsonOk(sampleDemoPeopleMap());
      if (path == '/api/demo/sessions' || path == '/api/sessions') {
        return jsonOk(sampleSessionMap(), status: 201);
      }
      if (path == '/api/items' && request.method == 'GET') {
        return jsonOk(cardsOverride ?? sampleItemCardsMap());
      }
      if (path == '/api/me/items') {
        return jsonOk(<String, Object?>{
          'items': <Object?>[sampleItemMap(mine: true)],
        });
      }
      if (path.startsWith('/api/items/') && path.endsWith('/like-it')) {
        return jsonOk(sampleItemCardsMap());
      }
      if (path.startsWith('/api/items/') && request.method == 'GET') {
        return jsonOk(itemOverride ?? sampleItemMap());
      }
      return jsonProblem(404, 'not_found');
    }),
  );
}

class FakePhotoPicker implements PhotoPicker {
  FakePhotoPicker({
    this.cameraPhoto,
    this.galleryPhotos = const <PickedPhoto>[],
    this.lostPhotos = const <PickedPhoto>[],
    this.cameraError,
    this.galleryError,
  });

  PickedPhoto? cameraPhoto;
  List<PickedPhoto> galleryPhotos;
  List<PickedPhoto> lostPhotos;
  Object? cameraError;
  Object? galleryError;
  int? lastGalleryLimit;
  int retrieveCalls = 0;

  @override
  Future<PickedPhoto?> pickFromCamera() async {
    if (cameraError != null) throw cameraError!;
    return cameraPhoto;
  }

  @override
  Future<List<PickedPhoto>> pickFromGallery({int? limit}) async {
    lastGalleryLimit = limit;
    if (galleryError != null) throw galleryError!;
    return limit == null ? galleryPhotos : galleryPhotos.take(limit).toList();
  }

  @override
  Future<List<PickedPhoto>> retrieveLostData() async {
    retrieveCalls++;
    return lostPhotos;
  }

  static PickedPhoto fakeImage([String name = 'kettle.jpg']) => PickedPhoto(
    bytes: Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6, 7, 8]),
    filename: name,
  );
}

/// The real files of the app, read at once: real waiting never ends in the
/// time of a widget test.
class DiskFiles extends AssetBundle {
  @override
  Future<ByteData> load(String key) =>
      Future<ByteData>.value(ByteData.sublistView(File(key).readAsBytesSync()));

  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      Future<String>.value(File(key).readAsStringSync());

  @override
  Future<T> loadStructuredData<T>(
    String key,
    Future<T> Function(String value) parser,
  ) async => parser(await loadString(key));
}

/// For page tests: real files never finish inside the fake time of a widget
/// test. The files themselves are tested in cache_test.dart.
class MemoryCache extends LocalCache {
  final Map<String?, CachedHome> _homes = <String?, CachedHome>{};
  final Map<String, CachedItem> _items = <String, CachedItem>{};
  final Map<String, List<WaitingMessage>> waiting =
      <String, List<WaitingMessage>>{};
  String? _lastMemberId;

  @override
  Future<CachedHome?> readHome(String? memberId) async => _homes[memberId];

  @override
  Future<void> writeHome(
    String? memberId,
    ItemCards cards, {
    DateTime? now,
  }) async {
    _homes[memberId] = CachedHome(
      savedAt: now ?? DateTime.now().toUtc(),
      cards: cards,
    );
  }

  @override
  Future<CachedItem?> readItem(String? memberId, String itemId) async =>
      _items['$memberId/$itemId'];

  @override
  Future<void> writeItem(String? memberId, Item item, {DateTime? now}) async {
    _items['$memberId/${item.id}'] = CachedItem(
      savedAt: now ?? DateTime.now().toUtc(),
      item: item,
    );
  }

  @override
  Future<List<WaitingMessage>> readWaiting(String memberId) async =>
      waiting[memberId] ?? const <WaitingMessage>[];

  @override
  Future<void> writeWaiting(String memberId, List<WaitingMessage> all) async {
    waiting[memberId] = all;
  }

  @override
  Future<String?> readLastMemberId() async => _lastMemberId;

  @override
  Future<void> writeLastMemberId(String memberId) async {
    _lastMemberId = memberId;
  }

  @override
  Future<void> clearLastMemberId() async {
    _lastMemberId = null;
  }

  @override
  Future<void> clearForMember(
    String? memberId, {
    bool keepWaiting = false,
  }) async {
    if (!keepWaiting) waiting.remove(memberId);
    _homes.remove(memberId);
    _items.removeWhere((String key, _) => key.startsWith('$memberId/'));
  }
}
