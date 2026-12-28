import 'dart:math';

import 'package:flutter/foundation.dart' hide Category;

import 'api.dart';
import 'local_cache.dart';
import 'models.dart';
import 'session.dart';

class Shop extends ChangeNotifier {
  Shop({required this.api, required this.session, required this.cache});

  final Api api;
  final Session session;
  final LocalCache cache;
  final Random _random = Random.secure();

  Rules? _rules;
  List<Category>? _categories;
  Future<Rules>? _rulesFuture;
  Future<List<Category>>? _categoriesFuture;
  int _itemsRevision = 0;
  bool _disposed = false;

  Rules get rules => _rules ?? Rules.fallback;
  bool get hasLoadedRules => _rules != null;
  List<Category> get categories => _categories ?? const <Category>[];
  int get itemsRevision => _itemsRevision;

  /// A deal reserves, sells and frees items without this class doing it.
  void itemsMayHaveChanged() {
    _itemsRevision++;
    _notify();
  }

  String? get _memberId => session.member?.id;

  String photoUrl(String photoId, int width) => api.photoUrl(photoId, width);

  String newIdempotencyKey() {
    final buffer = StringBuffer()
      ..write(DateTime.now().microsecondsSinceEpoch.toRadixString(36))
      ..write('-');
    for (var i = 0; i < 12; i++) {
      buffer.write(_random.nextInt(36).toRadixString(36));
    }
    return buffer.toString();
  }

  Future<Rules> loadRules({bool force = false}) {
    if (!force && _rules != null) {
      return Future<Rules>.value(_rules);
    }
    if (!force && _rulesFuture != null) {
      return _rulesFuture!;
    }
    final future = api
        .getRules()
        .then((Rules loaded) {
          _rules = loaded;
          _notify();
          return loaded;
        })
        .whenComplete(() {
          _rulesFuture = null;
        });
    _rulesFuture = future;
    return future;
  }

  Future<List<Category>> loadCategories({bool force = false}) {
    if (!force && _categories != null) {
      return Future<List<Category>>.value(_categories);
    }
    if (!force && _categoriesFuture != null) {
      return _categoriesFuture!;
    }
    final future = api
        .get('/api/categories')
        .then((Object? raw) {
          try {
            final parsed = Categories.fromJson(raw).categories;
            _categories = parsed;
            _notify();
            return parsed;
          } on FormatException {
            throw ApiProblem(status: 200, code: 'unavailable');
          }
        })
        .whenComplete(() {
          _categoriesFuture = null;
        });
    _categoriesFuture = future;
    return future;
  }

  Category? categoryBySlug(String? slug) {
    if (slug == null) {
      return null;
    }
    for (final category in categories) {
      if (category.slug == slug) {
        return category;
      }
    }
    return null;
  }

  Future<ItemCards> search(SearchQuery query, {String? cursor}) async {
    final raw = await api.get(
      '/api/items',
      query: query.toQueryParameters(cursor: cursor),
    );
    return _parse(raw, ItemCards.fromJson);
  }

  Future<CachedHome?> readCachedHome() => cache.readHome(_memberId);

  Future<void> saveCachedHome(ItemCards cards) =>
      cache.writeHome(_memberId, cards);

  Future<CachedItem?> readCachedItem(String id) =>
      cache.readItem(_memberId, id);

  Future<Item> getItem(String id) async {
    final memberId = _memberId;
    final raw = await api.get('/api/items/$id');
    final item = _parse(raw, Item.fromJson);
    if (_canCacheItem(memberId, item)) {
      await cache.writeItem(memberId, item);
    }
    return item;
  }

  Future<ItemCards> getSaved({String? cursor}) async {
    final raw = await api.get(
      '/api/me/saved',
      query: <String, String>{'cursor': ?cursor},
    );
    return _parse(raw, ItemCards.fromJson);
  }

  Future<void> setSaved(String itemId, {required bool saved}) => saved
      ? api.put('/api/items/$itemId/saved')
      : api.delete('/api/items/$itemId/saved');

  Future<ItemCards> getItemsLikeIt(String id) async {
    final raw = await api.get('/api/items/$id/like-it');
    return _parse(raw, ItemCards.fromJson);
  }

  Future<ItemList> getMyItems({String? cursor}) async {
    final raw = await api.get(
      '/api/me/items',
      query: cursor == null ? null : <String, String>{'cursor': cursor},
    );
    return _parse(raw, ItemList.fromJson);
  }

  Future<Item> createDraft(
    ItemDraft draft, {
    required String idempotencyKey,
  }) async {
    final raw = await api.post(
      '/api/items',
      body: draft.toCreateJson(),
      idempotencyKey: idempotencyKey,
    );
    final item = _parse(raw, Item.fromJson);
    _bumpItems();
    return item;
  }

  Future<Item> changeItem(
    String id,
    ItemDraft draft, {
    required int version,
  }) async {
    final memberId = _memberId;
    final raw = await api.put(
      '/api/items/$id',
      body: draft.toChangeJson(version),
    );
    final item = _parse(raw, Item.fromJson);
    if (memberId != null && _canCacheItem(memberId, item)) {
      await cache.writeItem(memberId, item);
    }
    _bumpItems();
    return item;
  }

  Future<Item> addPhoto(
    String itemId, {
    required List<int> bytes,
    required String filename,
    required String idempotencyKey,
    void Function(double progress)? onProgress,
  }) async {
    final raw = await api.uploadMultipart(
      '/api/items/$itemId/photos',
      fieldName: 'photo',
      bytes: bytes,
      filename: filename,
      idempotencyKey: idempotencyKey,
      onProgress: onProgress,
    );
    final item = _parse(raw, Item.fromJson);
    _bumpItems();
    return item;
  }

  Future<Item> orderPhotos(String itemId, List<String> photoIds) async {
    final raw = await api.put(
      '/api/items/$itemId/photos/order',
      body: <String, Object?>{'ids': photoIds},
    );
    final item = _parse(raw, Item.fromJson);
    _bumpItems();
    return item;
  }

  Future<Item> removePhoto(String itemId, String photoId) async {
    final raw = await api.delete('/api/items/$itemId/photos/$photoId');
    final item = _parse(raw, Item.fromJson);
    _bumpItems();
    return item;
  }

  Future<Item> publishItem(String id) async {
    final memberId = _memberId;
    final raw = await api.post('/api/items/$id/publish');
    final item = _parse(raw, Item.fromJson);
    if (memberId != null && _canCacheItem(memberId, item)) {
      await cache.writeItem(memberId, item);
    }
    _bumpItems();
    return item;
  }

  Future<Item> unpublishItem(String id) async {
    final memberId = _memberId;
    final raw = await api.post('/api/items/$id/unpublish');
    final item = _parse(raw, Item.fromJson);
    if (memberId != null && _canCacheItem(memberId, item)) {
      await cache.writeItem(memberId, item);
    }
    _bumpItems();
    return item;
  }

  bool _canCacheItem(String? memberId, Item item) {
    if (memberId != _memberId) {
      return false;
    }
    if (memberId == null &&
        (item.mine ||
            item.state == ItemState.draft ||
            item.state == ItemState.hidden ||
            item.state == ItemState.removed)) {
      return false;
    }
    return true;
  }

  Future<void> removeItem(String id) async {
    await api.delete('/api/items/$id');
    _bumpItems();
  }

  T _parse<T>(Object? raw, T Function(Object?) parser) {
    try {
      return parser(raw);
    } on FormatException {
      throw ApiProblem(status: 200, code: 'unavailable');
    }
  }

  void _bumpItems() {
    _itemsRevision++;
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
