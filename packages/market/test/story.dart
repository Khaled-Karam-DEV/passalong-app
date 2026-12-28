import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// One long story of three people, told to anything that speaks the contract.
/// Every answer becomes one line. Ids, times and tokens become names, so two
/// tellings can be compared line by line.
Future<List<String>> tellStory(
  http.Client client,
  String base, {
  required String mark,
  required Uint8List picture,
}) async {
  final teller = _Teller(client, base, mark);
  final a = await teller.join('Ann Seller', 'Cairo');
  final b = await teller.join('Ben Buyer', 'Giza');
  final c = await teller.join('Cem Other', 'Luxor');
  final t = teller;

  // Signing in
  await t.ask(
    'POST',
    '/api/members',
    body: {'email': 'x', 'password': 'short'},
  );
  await t.ask(
    'POST',
    '/api/members',
    body: {
      'email': 'ann.$mark@example.test',
      'password': 'long enough 1',
      'name': 'Twice',
      'keep': 'token',
    },
  );
  await t.ask(
    'POST',
    '/api/sessions',
    body: {
      'email': 'ann.$mark@example.test',
      'password': 'not the one',
      'keep': 'token',
    },
  );
  await t.ask('GET', '/api/me');
  await t.ask('GET', '/api/me', as: a);
  await t.ask(
    'PUT',
    '/api/me',
    as: a,
    body: {'name': ' Ann  Seller ', 'town': 'Cairo', 'language': 'ar'},
  );
  await t.ask('PUT', '/api/me', as: a, body: {'name': '', 'language': 'xx'});
  await t.ask('GET', '/api/rules');

  // Putting something up
  await t.ask(
    'POST',
    '/api/items',
    as: a,
    key: 'bad',
    body: {
      'title': 'x' * 81,
      'category': 'nothing',
      'condition': 'fine',
      'price': 1,
      'postage': -1,
    },
  );
  await t.ask(
    'POST',
    '/api/items',
    as: a,
    key: 'details',
    body: {
      'title': 'Chair',
      'category': 'home',
      'details': {'width_cm': 'wide', 'colour': 'red'},
    },
  );
  final draft = await t.ask(
    'POST',
    '/api/items',
    as: a,
    key: 'chair',
    body: {'title': 'Oak chair $mark'},
  );
  await t.ask(
    'POST',
    '/api/items',
    as: a,
    key: 'chair',
    body: {'title': 'Oak chair $mark'},
  );
  await t.ask(
    'POST',
    '/api/items',
    as: a,
    key: 'chair',
    body: {'title': 'Another'},
  );
  await t.ask('POST', '/api/items', as: a, body: {'title': 'No key'});
  final chair = draft['id'] as String;
  await t.ask('GET', '/api/items/$chair');
  await t.ask('GET', '/api/items/$chair', as: b);
  await t.ask('GET', '/api/items/$chair', as: a);
  await t.ask('POST', '/api/items/$chair/publish', as: a);
  await t.ask('POST', '/api/items/$chair/publish', as: b);
  await t.upload('/api/items/$chair/photos', a, 'photo-1', picture);
  await t.upload('/api/items/$chair/photos', a, 'photo-1', picture);
  final two = await t.upload('/api/items/$chair/photos', a, 'photo-2', picture);
  await t.upload('/api/items/$chair/photos', b, 'photo-3', picture);
  await t.upload(
    '/api/items/$chair/photos',
    a,
    'photo-4',
    Uint8List.fromList(utf8.encode('this is not a picture at all')),
  );
  final photos = [
    for (final photo in two['photos'] as List<Object?>)
      (photo! as Map<String, Object?>)['id']! as String,
  ];
  await t.ask(
    'PUT',
    '/api/items/$chair/photos/order',
    as: a,
    body: {'ids': photos.reversed.toList()},
  );
  await t.ask(
    'PUT',
    '/api/items/$chair/photos/order',
    as: a,
    body: {
      'ids': [photos.first],
    },
  );
  final full = {
    'title': 'Oak chair $mark',
    'description': 'Solid.\r\nOne scratch.',
    'category': 'home',
    'condition': 'good',
    'details': {'material': 'Oak', 'width_cm': '48'},
    'price': 10000,
    'postage': 700,
  };
  await t.ask('PUT', '/api/items/$chair', as: a, body: {...full, 'version': 9});
  await t.ask('PUT', '/api/items/$chair', as: a, body: full);
  final changed = await t.ask(
    'PUT',
    '/api/items/$chair',
    as: a,
    body: {...full, 'version': draft['version']},
  );
  await t.ask('POST', '/api/items/$chair/publish', as: a);
  await t.ask('POST', '/api/items/$chair/publish', as: a);
  await t.ask('DELETE', '/api/items/$chair/photos/${photos[1]}', as: a);
  await t.ask('DELETE', '/api/items/$chair/photos/${photos[0]}', as: a);
  await t.ask(
    'PUT',
    '/api/items/$chair',
    as: a,
    body: {'title': '', 'version': (changed['version'] as int) + 1},
  );
  await t.ask('GET', '/api/me/items', as: a);
  await t.ask('GET', '/api/items?q=$mark');
  await t.ask('GET', '/api/items?q=chai%20$mark&category=home&sort=cheap');
  await t.ask('GET', '/api/items?q=$mark&priceFrom=10001');
  await t.ask('GET', '/api/items?q=$mark&conditions=worn,for_parts');
  await t.ask('GET', '/api/items?sort=nice&priceFrom=-1&conditions=x');

  // Saving, and a lower price
  await t.ask('PUT', '/api/items/$chair/saved', as: a);
  await t.ask('PUT', '/api/items/$chair/saved', as: b);
  await t.ask('PUT', '/api/items/$chair/saved', as: b);
  await t.ask('GET', '/api/me/saved', as: b);
  final live = await t.ask('GET', '/api/items/$chair', as: b);
  await t.ask(
    'PUT',
    '/api/items/$chair',
    as: a,
    body: {...full, 'price': 9000, 'version': live['version']},
  );
  await t.ask('GET', '/api/me/news', as: b);
  await t.ask('DELETE', '/api/items/$chair/saved', as: b);
  await t.ask('GET', '/api/me/saved', as: b);

  // Talking
  await t.ask('POST', '/api/items/$chair/talk', as: a);
  final talk = await t.ask('POST', '/api/items/$chair/talk', as: b);
  final talkId = talk['id'] as String;
  await t.ask('GET', '/api/talks/$talkId', as: c);
  await t.ask('GET', '/api/me/talks', as: a);
  final said = {'clientId': t.uuid(1), 'body': 'Is it\r\nstill there? '};
  await t.ask('POST', '/api/talks/$talkId/messages', as: b, body: said);
  await t.ask('POST', '/api/talks/$talkId/messages', as: b, body: said);
  await t.ask('POST', '/api/talks/$talkId/messages', as: a, body: said);
  await t.ask(
    'POST',
    '/api/talks/$talkId/messages',
    as: b,
    body: {'clientId': t.uuid(2), 'body': ' \u200B '},
  );
  await t.ask('GET', '/api/me/counts', as: a);
  final heard = await t.ask('GET', '/api/talks/$talkId/messages', as: a);
  final first = (heard['messages'] as List<Object?>).first;
  await t.ask(
    'PUT',
    '/api/talks/$talkId/seen',
    as: a,
    body: {'messageId': (first! as Map<String, Object?>)['id']},
  );
  await t.ask('GET', '/api/me/counts', as: a);

  // Offers
  Future<Map<String, Object?>> offer(String who, int amount, String key) =>
      t.ask(
        'POST',
        '/api/items/$chair/offers',
        as: who,
        key: key,
        body: {'amount': amount},
      );
  await offer(a, 8000, 'own');
  await offer(b, 4499, 'low');
  await offer(b, 9001, 'high');
  await offer(b, 0, 'zero');
  final low = await offer(b, 4500, 'offer-1');
  await offer(b, 5000, 'offer-2');
  await offer(c, 6000, 'offer-c');
  final lowId = low['id'] as String;
  await t.ask('POST', '/api/offers/$lowId/accept', as: b, key: 'mine');
  await t.ask('POST', '/api/offers/$lowId/decline', as: c, key: 'other');
  await t.ask('GET', '/api/offers/$lowId', as: a);
  final higher = await t.ask(
    'POST',
    '/api/offers/$lowId/counter',
    as: a,
    key: 'counter',
    body: {'amount': 8000},
  );
  await t.ask('GET', '/api/offers/$lowId', as: b);
  await t.ask('GET', '/api/me/talks', as: b);
  final order = await t.ask(
    'POST',
    '/api/offers/${higher['id']}/accept',
    as: b,
    key: 'accept',
  );
  await t.ask(
    'POST',
    '/api/offers/${higher['id']}/accept',
    as: b,
    key: 'accept',
  );
  await t.ask('GET', '/api/offers/${higher['id']}', as: b);
  await offer(c, 6000, 'too-late');
  await t.ask('GET', '/api/me/news', as: a);
  await t.ask('GET', '/api/me/news', as: b);
  await t.ask('GET', '/api/me/news', as: c);

  // The order
  final path = '/api/orders/${order['id']}';
  Future<Map<String, Object?>> act(
    String who,
    String what, [
    Object? body,
    String? key,
  ]) => t.ask('POST', '$path/$what', as: who, key: key ?? what, body: body);
  await t.ask('GET', path, as: c);
  await act(a, 'pay', {'card': 'good'}, 'pay-a');
  await act(b, 'pay', {'card': 'good'}, 'pay-b');
  const address = {
    'name': ' Ben ',
    'street': '1 Test Road',
    'town': 'Giza',
    'country': 'Egypt',
  };
  await act(b, 'pay', {'card': 'refused', 'address': address}, 'pay-c');
  await act(b, 'pay', {'card': 'refused', 'address': address}, 'pay-c');
  await act(b, 'pay', {'card': 'good', 'address': address});
  await act(b, 'pay', {'card': 'good', 'address': address});
  await act(b, 'cancel');
  await t.ask('GET', path, as: a);
  await t.ask('GET', '/api/me/wallet', as: a);
  await act(b, 'send', {'tracking': ''}, 'send-b');
  await act(a, 'send', {'tracking': 'x' * 201}, 'send-long');
  await act(a, 'send', {'tracking': ' AB 12 '});
  await act(a, 'right', null, 'right-a');
  await act(b, 'pass', null, 'pass-early');

  // Something is wrong, and then it is right after all
  await act(b, 'problem', {'reason': 'ugly', 'words': 'x'}, 'problem-1');
  await act(b, 'problem', {'reason': 'damaged', 'words': ' '}, 'problem-2');
  await act(b, 'problem', {'reason': 'damaged', 'words': 'A leg is loose.'});
  await t.upload('$path/problem/photos', b, 'trouble-1', picture);
  await t.upload('$path/problem/photos', a, 'trouble-2', picture);
  await t.ask('GET', '$path/trust', as: a);
  await act(b, 'review', {'stars': 5}, 'review-early');
  await act(b, 'right');
  await t.ask('GET', path, as: a);
  await t.ask('GET', '$path/trust', as: b);
  await t.ask('GET', '/api/me/wallet', as: a);
  await t.ask('GET', '/api/me/orders?side=buying', as: b);
  await t.ask('GET', '/api/me/orders?side=selling', as: a);
  await t.ask('GET', '/api/me/orders?side=both', as: a);

  // What they say about each other
  await act(b, 'review', {'stars': 6}, 'review-6');
  await act(b, 'review', {'stars': 4, 'words': 'Good chair.'});
  await act(b, 'review', {'stars': 1}, 'review-again');
  await t.ask('GET', '$path/trust', as: a);
  await act(a, 'review', {'stars': 5}, 'review-a');
  await t.ask('GET', '$path/trust', as: b);
  final seller = (order['seller']! as Map<String, Object?>)['id']! as String;
  await t.ask('GET', '/api/members/$seller/reviews');
  await t.ask('GET', '/api/members/$seller');

  // Money
  Future<void> payOut(int amount, String key) => t.ask(
    'POST',
    '/api/me/payouts',
    as: a,
    key: key,
    body: {'amount': amount},
  );
  await payOut(8701, 'too-much');
  await payOut(0, 'nothing');
  await payOut(700, 'payout');
  await payOut(700, 'payout');

  // Passing it on
  await act(a, 'pass', null, 'pass-a');
  final passed = await act(b, 'pass');
  await act(b, 'pass', null, 'pass-again');
  await t.ask('GET', '/api/items/${passed['itemId']}', as: b);

  // A second thing without postage, and all ways to give up
  final cup = await t.ask(
    'POST',
    '/api/items',
    as: a,
    key: 'cup',
    body: {...full, 'title': 'Tin cup $mark', 'price': 1010, 'postage': 0},
  );
  final cupId = cup['id'] as String;
  await t.upload('/api/items/$cupId/photos', a, 'photo-cup', picture);
  await t.ask('POST', '/api/items/$cupId/publish', as: a);
  await t.ask('GET', '/api/items/$cupId/like-it?x=$mark', as: b, quiet: true);
  final gone = await t.ask(
    'POST',
    '/api/items/$cupId/offers',
    as: c,
    key: 'cup-offer',
    body: {'amount': 1000},
  );
  await t.ask(
    'POST',
    '/api/offers/${gone['id']}/withdraw',
    as: c,
    key: 'withdraw',
  );
  final again = await t.ask(
    'POST',
    '/api/items/$cupId/offers',
    as: c,
    key: 'cup-offer-2',
    body: {'amount': 1000},
  );
  await t.ask('POST', '/api/items/$cupId/unpublish', as: a);
  await t.ask('GET', '/api/offers/${again['id']}', as: c);
  await t.ask('POST', '/api/items/$cupId/publish', as: a);
  await t.ask('POST', '/api/items/$cupId/orders', as: a, key: 'buy-own');
  final buy = await t.ask(
    'POST',
    '/api/items/$cupId/orders',
    as: b,
    key: 'buy',
  );
  await t.ask('POST', '/api/items/$cupId/orders', as: c, key: 'buy-c');
  await t.ask('DELETE', '/api/items/$cupId', as: a);
  await t.ask('POST', '/api/items/$cupId/unpublish', as: a);
  final cupOrder = '/api/orders/${buy['id']}';
  await t.ask(
    'POST',
    '$cupOrder/pay',
    as: b,
    key: 'pay-cup',
    body: {'card': 'good', 'address': address},
  );
  await t.ask('POST', '$cupOrder/cancel', as: a, key: 'cancel-cup');
  await t.ask('POST', '$cupOrder/cancel', as: b, key: 'cancel-twice');
  await t.ask('GET', '/api/items/$cupId', as: b);
  await t.ask('GET', '/api/me/wallet', as: a);
  await t.ask('GET', '/api/me/news', as: b);
  await t.ask('PUT', '/api/me/news/seen', as: b);
  await t.ask('GET', '/api/me/counts', as: b);
  await t.ask('GET', '/api/talks/$talkId/messages', as: b);

  // Reports, and leaving
  Future<void> report(String who, String reason) => t.ask(
    'POST',
    '/api/items/$cupId/reports',
    as: who,
    body: {'reason': reason, 'words': ''},
  );
  await report(a, 'fake');
  await report(b, 'boring');
  await report(b, 'fake');
  await report(b, 'rude');
  Future<void> close(String who, String password) =>
      t.ask('POST', '/api/me/close', as: who, body: {'password': password});
  await close(a, 'long enough 1');
  await payOut(8000, 'the-rest');
  await close(a, 'long enough 2');
  await close(a, 'long enough 1');
  await t.ask('GET', '/api/me', as: a);
  await t.ask('GET', '/api/items/$cupId', as: b);
  await t.ask('GET', path, as: b);
  await t.ask('GET', '/api/me/talks', as: b);
  await t.ask('GET', '/api/members/$seller');
  await t.ask('DELETE', '/api/sessions/current', as: b);
  await t.ask('GET', '/api/me', as: b);
  return t.lines;
}

class _Teller {
  _Teller(this._client, this._base, this._mark);

  final http.Client _client;
  final String _base;
  final String _mark;
  final List<String> lines = [];
  final Map<String, String> _names = {};

  String uuid(int number) =>
      '00000000-0000-4000-8000-${'$number'.padLeft(12, '0')}';

  Future<String> join(String name, String town) async {
    final first = name.split(' ').first.toLowerCase();
    final answer = await ask(
      'POST',
      '/api/members',
      body: {
        'email': '$first.$_mark@example.test',
        'password': 'long enough 1',
        'name': name,
        'town': town,
        'keep': 'token',
      },
    );
    return answer['token']! as String;
  }

  Future<Map<String, Object?>> ask(
    String method,
    String path, {
    String? as,
    String? key,
    Object? body,
    bool quiet = false,
  }) async {
    final request = http.Request(method, Uri.parse('$_base$path'));
    _head(request, as, key);
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return _note(request, quiet: quiet);
  }

  Future<Map<String, Object?>> upload(
    String path,
    String as,
    String key,
    Uint8List bytes,
  ) async {
    final request = http.MultipartRequest('POST', Uri.parse('$_base$path'))
      ..files.add(
        http.MultipartFile.fromBytes('photo', bytes, filename: 'a.jpg'),
      );
    _head(request, as, key);
    return _note(request);
  }

  void _head(http.BaseRequest request, String? as, String? key) {
    request.headers['x-passalong'] = '1';
    if (as != null) {
      request.headers['authorization'] = 'Bearer $as';
    }
    if (key != null) {
      request.headers['idempotency-key'] = '$_mark-$key'.padRight(8, '0');
    }
  }

  Future<Map<String, Object?>> _note(
    http.BaseRequest request, {
    bool quiet = false,
  }) async {
    final answer = await http.Response.fromStream(await _client.send(request));
    final json = answer.bodyBytes.isEmpty
        ? null
        : jsonDecode(utf8.decode(answer.bodyBytes));
    final what = _plain('${request.method} ${request.url.path}');
    lines.add(
      quiet
          ? '$what -> ${answer.statusCode}'
          : '$what -> ${answer.statusCode} ${_plain(jsonEncode(_sorted(json)))}',
    );
    return json is Map<String, Object?> ? json : const {};
  }

  static Object? _sorted(Object? json) => switch (json) {
    final Map<String, Object?> map => {
      for (final key in map.keys.toList()..sort()) key: _sorted(map[key]),
    },
    final List<Object?> list => list.map(_sorted).toList(),
    _ => json,
  };

  static final _changing = RegExp(
    '"token":"[^"]+"'
    r'|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
    r'|\d{4}-\d\d-\d\dT[\d:.]+Z',
  );

  String _plain(String text) => text
      .replaceAllMapped(_changing, (match) {
        final found = match[0]!;
        if (found.startsWith('"token"')) {
          return '"token":"…"';
        }
        if (found.endsWith('Z')) {
          return 'time';
        }
        return _names.putIfAbsent(found, () => 'id${_names.length + 1}');
      })
      .replaceAll(_mark, 'MARK');
}
