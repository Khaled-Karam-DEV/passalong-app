import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'live_line.dart';
import 'json_parse.dart';
import 'models.dart';
import 'outbox.dart';
import 'shop.dart';

/// Talks, offers, orders, money and news of the person who is signed in, and
/// the line over which the server says what changed.
class Deals extends ChangeNotifier {
  Deals({required this.shop}) {
    outbox = Outbox(
      api: api,
      cache: shop.cache,
      onDelivered: (String talkId, Message message) =>
          _delivered.add((talkId, message)),
    );
    _line = LiveLine(api: api, onNews: _onNews);
    shop.session.addListener(_onSession);
    _onSession();
  }

  final Shop shop;
  late final Outbox outbox;
  late final LiveLine _line;
  final StreamController<LiveNews> _news =
      StreamController<LiveNews>.broadcast();
  final StreamController<(String, Message)> _delivered =
      StreamController<(String, Message)>.broadcast();

  String? _memberId;
  bool _inFront = true;
  bool _disposed = false;
  int _talksNew = 0;
  int _newsNew = 0;

  Api get api => shop.api;
  Stream<LiveNews> get news => _news.stream;
  Stream<(String, Message)> get delivered => _delivered.stream;
  int get talksNew => _talksNew;
  int get newsNew => _newsNew;

  /// The app came to the front or left it. A hidden app holds no line.
  void setInFront(bool inFront) {
    _inFront = inFront;
    _turnLine();
  }

  void _onSession() {
    final memberId = shop.session.member?.id;
    if (memberId == _memberId) {
      return;
    }
    _memberId = memberId;
    _talksNew = 0;
    _newsNew = 0;
    _line.close();
    unawaited(outbox.changeMember(memberId));
    _notify();
    _turnLine();
  }

  void _turnLine() {
    if (_memberId != null && _inFront && !_disposed) {
      _line.open();
    } else {
      _line.close();
    }
  }

  void _onNews(LiveNews news) {
    if (_disposed) {
      return;
    }
    if (news.kind == 'again') {
      unawaited(outbox.deliver());
    }
    if (news.kind == 'order' || news.kind == 'again') {
      shop.itemsMayHaveChanged();
    }
    _news.add(news);
    unawaited(loadCounts());
  }

  Future<void> loadCounts() async {
    final memberId = _memberId;
    if (memberId == null) {
      return;
    }
    try {
      final raw = await api.get('/api/me/counts');
      if (_disposed || memberId != _memberId || raw is! Map<String, Object?>) {
        return;
      }
      _talksNew = raw['talks'] is int ? raw['talks']! as int : 0;
      _newsNew = raw['news'] is int ? raw['news']! as int : 0;
      _notify();
    } on ApiProblem {
      // The numbers stay as they are until the next news.
    }
  }

  // Talks

  Future<Talk> openTalk(String itemId) =>
      _post('/api/items/$itemId/talk', null, null, Talk.fromJson);

  Future<RowPage<Talk>> talks({String? cursor}) =>
      _list('/api/me/talks', 'talks', Talk.fromJson, cursor);

  Future<Talk> talk(String id) => _get('/api/talks/$id', Talk.fromJson);

  Future<RowPage<Message>> messages(String talkId, {String? cursor}) => _list(
    '/api/talks/$talkId/messages',
    'messages',
    Message.fromJson,
    cursor,
  );

  Future<void> see(String talkId, String messageId) async {
    await api.put(
      '/api/talks/$talkId/seen',
      body: <String, Object?>{'messageId': messageId},
    );
    unawaited(loadCounts());
  }

  // Offers

  Future<Offer> offer(String id) => _get('/api/offers/$id', Offer.fromJson);

  Future<Offer> makeOffer(String itemId, int amount, String key) =>
      _post('/api/items/$itemId/offers', _amount(amount), key, Offer.fromJson);

  /// [answer] is accept, decline or withdraw.
  Future<void> answerOffer(String id, String answer, String key) async {
    await api.post('/api/offers/$id/$answer', idempotencyKey: key);
    shop.itemsMayHaveChanged();
  }

  Future<void> counterOffer(String id, int amount, String key) => api.post(
    '/api/offers/$id/counter',
    body: _amount(amount),
    idempotencyKey: key,
  );

  // Orders

  Future<Order> buyNow(String itemId, String key) =>
      _order('/api/items/$itemId/orders', null, key);

  Future<Order> order(String id) => _get('/api/orders/$id', Order.fromJson);

  Future<RowPage<Order>> orders(DealSide side, {String? cursor}) => _list(
    '/api/me/orders',
    'orders',
    Order.fromJson,
    cursor,
    <String, String>{'side': side.wire},
  );

  Future<Order> payOrder(
    String id, {
    required Address? address,
    required bool refuseCard,
    required String key,
  }) => _order('/api/orders/$id/pay', <String, Object?>{
    'address': ?address?.toJson(),
    'card': refuseCard ? 'refused' : 'good',
  }, key);

  Future<Order> cancelOrder(String id, String key) =>
      _order('/api/orders/$id/cancel', null, key);

  Future<Order> sendOrder(String id, String tracking, String key) => _order(
    '/api/orders/$id/send',
    <String, Object?>{'tracking': tracking},
    key,
  );

  Future<Order> orderIsRight(String id, String key) =>
      _order('/api/orders/$id/right', null, key);

  /// The id of the draft, or of the item that was made before.
  Future<String> passAlong(String orderId, String key) => _post(
    '/api/orders/$orderId/pass',
    null,
    key,
    (Object? json) => readString(asJsonMap(json, 'PassedItem'), 'itemId'),
  );

  // Money and news

  Future<Wallet> wallet() => _get('/api/me/wallet', Wallet.fromJson);

  Future<Wallet> payOut(int amount, String key) =>
      _post('/api/me/payouts', _amount(amount), key, Wallet.fromJson);

  Future<RowPage<News>> newsPage({String? cursor}) =>
      _list('/api/me/news', 'news', News.fromJson, cursor);

  Future<void> seeNews() async {
    await api.put('/api/me/news/seen');
    unawaited(loadCounts());
  }

  Map<String, Object?> _amount(int amount) => <String, Object?>{
    'amount': amount,
  };

  Future<Order> _order(String path, Object? body, String key) async {
    final order = await _post(path, body, key, Order.fromJson);
    shop.itemsMayHaveChanged();
    return order;
  }

  Future<T> _get<T>(String path, T Function(Object?) parse) async =>
      _parse(await api.get(path), parse);

  Future<T> _post<T>(
    String path,
    Object? body,
    String? key,
    T Function(Object?) parse,
  ) async =>
      _parse(await api.post(path, body: body, idempotencyKey: key), parse);

  Future<RowPage<T>> _list<T>(
    String path,
    String name,
    T Function(Object?) parse,
    String? cursor, [
    Map<String, String> query = const <String, String>{},
  ]) async {
    final raw = await api.get(
      path,
      query: <String, String>{...query, 'cursor': ?cursor},
    );
    return _parse(
      raw,
      (Object? json) => RowPage<T>.fromJson(json, name, parse),
    );
  }

  T _parse<T>(Object? raw, T Function(Object?) parse) {
    try {
      return parse(raw);
    } on FormatException {
      throw ApiProblem(status: 200, code: 'unavailable');
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    shop.session.removeListener(_onSession);
    _line.close();
    outbox.dispose();
    unawaited(_news.close());
    unawaited(_delivered.close());
    super.dispose();
  }
}
