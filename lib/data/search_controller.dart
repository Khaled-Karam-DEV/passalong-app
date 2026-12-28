import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'models.dart';
import 'shop.dart';

class SearchState extends ChangeNotifier {
  SearchState({
    required this.shop,
    SearchQuery initialQuery = const SearchQuery(),
    this.useHomeCache = false,
  }) : _query = initialQuery;

  final Shop shop;
  final bool useHomeCache;

  SearchQuery _query;
  List<ItemCard> _items = const <ItemCard>[];
  String? _nextCursor;
  bool _similar = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasSearched = false;
  ApiProblem? _error;
  ApiProblem? _loadMoreError;
  DateTime? _offlineSince;
  Timer? _debounce;
  int _generation = 0;
  bool _disposed = false;

  SearchQuery get query => _query;
  List<ItemCard> get items => _items;
  String? get nextCursor => _nextCursor;
  bool get hasMore => _nextCursor != null && _nextCursor!.isNotEmpty;
  bool get similar => _similar;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get hasSearched => _hasSearched;
  ApiProblem? get error => _error;
  ApiProblem? get loadMoreError => _loadMoreError;
  DateTime? get offlineSince => _offlineSince;

  bool get _isDefaultHome =>
      useHomeCache && _query.q.isEmpty && !_query.hasFilters;

  void debounceSearch(
    SearchQuery nextQuery, {
    Duration delay = const Duration(milliseconds: 300),
  }) {
    if (_disposed) {
      return;
    }
    _query = nextQuery;
    _debounce?.cancel();
    _debounce = Timer(delay, () {
      if (!_disposed) {
        unawaited(run(nextQuery));
      }
    });
    _notify();
  }

  Future<void> run(SearchQuery nextQuery) async {
    if (_disposed) {
      return;
    }
    _debounce?.cancel();
    _query = nextQuery;
    final gen = ++_generation;
    _loading = true;
    _loadingMore = false;
    _error = null;
    _loadMoreError = null;
    _notify();

    DateTime? cachedAt;
    if (_isDefaultHome && _items.isEmpty) {
      final cached = await shop.readCachedHome();
      if (_disposed || gen != _generation) {
        return;
      }
      if (cached != null) {
        cachedAt = cached.savedAt;
        _items = cached.cards.items;
        _nextCursor = cached.cards.next;
        _similar = cached.cards.similar;
        _hasSearched = true;
        _notify();
      }
    }

    final memberId = shop.session.member?.id;
    try {
      final result = await shop.search(nextQuery);
      if (_disposed || gen != _generation) {
        return;
      }
      final next = result.next;
      _items = result.items;
      _nextCursor = next == null || next.isEmpty ? null : next;
      _similar = result.similar;
      _hasSearched = true;
      _loading = false;
      _error = null;
      _offlineSince = null;
      _notify();
      if (_isDefaultHome && memberId == shop.session.member?.id) {
        unawaited(shop.saveCachedHome(result));
      }
    } on ApiProblem catch (problem) {
      if (_disposed || gen != _generation) {
        return;
      }
      _loading = false;
      _hasSearched = true;
      if (_isDefaultHome && _items.isNotEmpty) {
        if (cachedAt == null) {
          final cached = await shop.readCachedHome();
          if (_disposed || gen != _generation) {
            return;
          }
          cachedAt = cached?.savedAt;
        }
        if (problem.isOffline && cachedAt != null) {
          _offlineSince = cachedAt;
        }
      }
      _error = problem;
      _notify();
    }
  }

  Future<void> loadMore({bool fromScroll = false}) async {
    final cursor = _nextCursor;
    if (_disposed ||
        _loading ||
        _loadingMore ||
        cursor == null ||
        cursor.isEmpty) {
      return;
    }
    if (fromScroll && (_loadMoreError != null || _offlineSince != null)) {
      return;
    }
    final gen = _generation;
    _loadingMore = true;
    _loadMoreError = null;
    _notify();

    try {
      final page = await shop.search(_query, cursor: cursor);
      if (_disposed || gen != _generation) {
        return;
      }
      final seen = _items.map((ItemCard c) => c.id).toSet();
      final merged = <ItemCard>[
        ..._items,
        ...page.items.where((ItemCard c) => seen.add(c.id)),
      ];
      final next = page.next;
      _items = merged;
      _nextCursor = next == null || next.isEmpty ? null : next;
      _loadingMore = false;
      _loadMoreError = null;
      _notify();
    } on ApiProblem catch (problem) {
      if (_disposed || gen != _generation) {
        return;
      }
      _loadingMore = false;
      _loadMoreError = problem;
      _notify();
    }
  }

  Future<void> retry() => run(_query);

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }
}
