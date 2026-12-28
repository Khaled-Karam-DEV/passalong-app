import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:market/market.dart';
import 'package:test/test.dart';

import 'shop.dart';

typedef Json = Map<String, Object?>;

/// People who press everything at any time. Whatever they do, no cent may get
/// lost, a refused request may change nothing, and the journal must tell the
/// same story again.
class Crowd {
  Crowd(this.shop, this.clock, int seed) : _dice = Random(seed);

  Market shop;
  final TestClock clock;
  final Random _dice;
  final List<String> tokens = [];
  final Map<int, int> answers = {};
  int _key = 0;

  T _any<T>(List<T> all) => all[_dice.nextInt(all.length)];

  void arrive() {
    for (final person in const ['buyer', 'seller']) {
      final answer = shop.answer(
        Call(
          'POST',
          '/api/demo/sessions',
          body: {'person': person, 'keep': 'token'},
        ),
      );
      tokens.add((answer.json! as Json)['token']! as String);
    }
    for (var i = 0; i < 3; i++) {
      final answer = shop.answer(
        Call(
          'POST',
          '/api/members',
          body: {
            'email': 'p$i@example.test',
            'password': 'long enough 1',
            'name': 'P$i',
            'keep': 'token',
          },
        ),
      );
      tokens.add((answer.json! as Json)['token']! as String);
    }
  }

  List<Json> _list(String token, String path, String name) {
    final uri = Uri.parse(path);
    final answer = shop.answer(
      Call('GET', uri.path, query: uri.queryParameters, token: token),
    );
    final rows = (answer.json! as Json)[name] as List<Object?>?;
    return rows?.cast<Json>() ?? const [];
  }

  /// Everything that anybody can see.
  String look() => jsonEncode([
    shop.ledger.balances,
    shop.ledger.transfers.length,
    for (final token in tokens)
      for (final path in const [
        '/api/me/items',
        '/api/me/saved',
        '/api/me/talks',
        '/api/me/news',
        '/api/me/wallet',
        '/api/me/orders?side=buying',
        '/api/me/orders?side=selling',
      ])
        shop
            .answer(
              Call(
                'GET',
                Uri.parse(path).path,
                query: Uri.parse(path).queryParameters,
                token: token,
              ),
            )
            .json,
  ]);

  Call _step() {
    final token = _any(tokens);
    final key = 'chaos-key-${_dice.nextInt(20) == 0 ? _key : ++_key}';
    Call post(String path, [Object? body]) =>
        Call('POST', path, token: token, key: key, body: body);
    final live = _list(token, '/api/items', 'items');
    final buying = _list(token, '/api/me/orders?side=buying', 'orders');
    final selling = _list(token, '/api/me/orders?side=selling', 'orders');
    final all = [...buying, ...selling];
    final open = [
      for (final order in all)
        if ((order['can']! as List<Object?>).isNotEmpty) order,
    ];
    final orders = open.isNotEmpty && _dice.nextInt(5) > 0 ? open : all;
    final talks = _list(token, '/api/me/talks', 'talks');
    final mine = _list(token, '/api/me/items', 'items');
    switch (_dice.nextInt(16)) {
      case 0 when live.isNotEmpty:
        return post('/api/items/${_any(live)['id']}/orders');
      case 1 || 2 when live.isNotEmpty:
        final card = _any(live);
        final price = card['price']! as int;
        return post('/api/items/${card['id']}/offers', {
          'amount': price * (40 + _dice.nextInt(65)) ~/ 100,
        });
      case 3 || 4 when talks.isNotEmpty:
        final offer = _any([
          for (final talk in talks)
            if (talk['offer'] != null) talk['offer'] as Json?,
          null,
        ]);
        if (offer != null) {
          final what = _any(const ['accept', 'decline', 'counter', 'withdraw']);
          return post('/api/offers/${offer['id']}/$what', {
            if (what == 'counter') 'amount': offer['amount'],
          });
        }
      case 5 || 6 || 7 || 8 || 9 when orders.isNotEmpty:
        final order = _any(orders);
        final can = (order['can']! as List<Object?>).cast<String>();
        final what = can.isNotEmpty && _dice.nextInt(4) > 0
            ? _any(can)
            : _any(const ['pay', 'cancel', 'send', 'right', 'problem', 'pass']);
        return post('/api/orders/${order['id']}/$what', switch (what) {
          'pay' => {
            'card': _dice.nextInt(5) == 0 ? 'refused' : 'good',
            'address': {
              'name': 'A',
              'street': 'B',
              'town': 'C',
              'country': 'D',
            },
          },
          'send' => {'tracking': 'T'},
          'problem' => {'reason': 'damaged', 'words': 'Broken'},
          _ => null,
        });
      case 10 when orders.isNotEmpty:
        final wrong = [
          for (final order in all)
            if (order['state'] == 'problem') order,
        ];
        return post('/api/demo/decide', {
          'orderId': _any(wrong.isEmpty ? orders : wrong)['id'],
          'decision': _any(const ['all', 'pay']),
        });
      case 11 when orders.isNotEmpty:
        return post('/api/orders/${_any(orders)['id']}/review', {
          'stars': _dice.nextInt(7),
        });
      case 12:
        return post('/api/me/payouts', {'amount': _dice.nextInt(6000)});
      case 13 when mine.isNotEmpty:
        final item = _any(mine);
        return switch (_dice.nextInt(4)) {
          0 => post('/api/items/${item['id']}/publish'),
          1 => post('/api/items/${item['id']}/unpublish'),
          2 when _dice.nextInt(6) == 0 => Call(
            'DELETE',
            '/api/items/${item['id']}',
            token: token,
          ),
          _ => Call(
            'PUT',
            '/api/items/${item['id']}',
            token: token,
            body: {
              ...item,
              'price': 100 + _dice.nextInt(9000),
              'version': _dice.nextInt(8) == 0 ? 99 : item['version'],
            },
          ),
        };
      case 14 when live.isNotEmpty:
        return Call(
          'PUT',
          '/api/items/${_any(live)['id']}/saved',
          token: token,
        );
    }
    // Mostly minutes, sometimes days: so people pay in time, or too late.
    clock.pass(
      _dice.nextInt(6) == 0
          ? Duration(hours: _dice.nextInt(24 * 6))
          : Duration(minutes: _dice.nextInt(12)),
    );
    return Call('PUT', '/api/me/news/seen', token: token);
  }

  /// Somebody puts up a new thing, so that the shop is never empty.
  void _bring([String? by]) {
    final token = by ?? _any(tokens);
    Json ask(String method, String path, {Object? body, Upload? upload}) {
      final answer = shop.answer(
        Call(
          method,
          path,
          token: token,
          key: 'chaos-key-${++_key}',
          body: body,
          upload: upload,
        ),
      );
      expect(answer.status, lessThan(300), reason: jsonEncode(answer.json));
      return answer.json! as Json;
    }

    final item = ask(
      'POST',
      '/api/items',
      body: {
        'title': 'Thing $_key',
        'category': 'home',
        'condition': 'good',
        'description': 'A thing',
        'price': 100 + _dice.nextInt(9000),
        'postage': _dice.nextInt(3) * 250,
      },
    );
    final path = '/api/items/${item['id']}';
    ask('POST', '$path/photos', upload: Upload(_smallPicture));
    ask('POST', '$path/publish');
  }

  (Call, Answer) act() {
    if (_list(tokens.first, '/api/items', 'items').length < 10) {
      _bring();
    }
    final call = _step();
    // What is due happens first. It is not the work of this request.
    shop.tick();
    final before = look();
    final answer = shop.answer(call);
    answers.update(answer.status, (count) => count + 1, ifAbsent: () => 1);
    if (answer.status >= 400 && answer.status != 402) {
      expect(look(), before, reason: '${call.method} ${call.path} changed it');
    }
    checkBooks();
    return (call, answer);
  }

  void checkBooks() {
    final books = shop.ledger.balances;
    expect(books.values.fold(0, (sum, amount) => sum + amount), 0);
    final held = <String, int>{};
    for (final token in tokens) {
      for (final order in _list(
        token,
        '/api/me/orders?side=selling',
        'orders',
      )) {
        final open = const {'held', 'sent', 'problem'}.contains(order['state']);
        held['hold:${order['id']}'] = open ? order['total']! as int : 0;
      }
    }
    for (final MapEntry(key: account, value: amount) in books.entries) {
      if (account != Ledger.outside) {
        expect(amount, greaterThanOrEqualTo(0), reason: account);
      }
      if (held.containsKey(account)) {
        expect(amount, held[account], reason: account);
      }
    }
  }
}

/// The same people, and everything else they can do: write, change photos, sign
/// out, come back, leave for good, report, and look at what is not theirs.
class Street extends Crowd {
  Street(super.shop, super.clock, super.seed, this.done);

  static const String _password = 'long enough 1';

  /// What worked, by name.
  final Map<String, int> done;
  String _doing = '';

  Call _named(
    String name,
    String method,
    String path,
    String token, [
    Object? body,
    Upload? upload,
  ]) {
    _doing = name;
    return Call(
      method,
      path,
      token: token,
      key: 'street-key-${++_key}',
      body: body,
      upload: upload,
    );
  }

  @override
  Call _step() {
    _doing = 'deal';
    switch (_dice.nextInt(10)) {
      case 0 || 1 || 2:
        return super._step();
      case 3 || 4 || 5:
        if (_goOn() case final Call next) {
          return next;
        }
    }
    final token = _any(tokens);
    final talks = _list(token, '/api/me/talks', 'talks');
    final mine = [
      for (final item in _list(token, '/api/me/items', 'items'))
        if (item['state'] == 'draft' || item['state'] == 'live') item,
    ];
    final live = _list(token, '/api/items', 'items');
    final orders = [
      ..._list(token, '/api/me/orders?side=buying', 'orders'),
      ..._list(token, '/api/me/orders?side=selling', 'orders'),
    ];
    switch (_dice.nextInt(14)) {
      case 0 || 1 when talks.isNotEmpty:
        return _named(
          'write',
          'POST',
          '/api/talks/${_any(talks)['id']}/messages',
          token,
          {
            'clientId': 'words-${_dice.nextInt(400)}',
            'body': _any(const ['Hello', 'سلام', '  ', '🙂', '\u202Eolleh']),
          },
        );
      case 2 when talks.isNotEmpty:
        final talk = _any(talks);
        final last = talk['last'] as Json?;
        return _named('read', 'PUT', '/api/talks/${talk['id']}/seen', token, {
          'messageId': last?['id'],
        });
      case 3 || 4 || 5 when mine.isNotEmpty:
        final item = _any(mine);
        final photos = [
          for (final photo in item['photos']! as List<Object?>)
            (photo! as Json)['id']! as String,
        ];
        final path = '/api/items/${item['id']}/photos';
        return switch (_dice.nextInt(4)) {
          0 when photos.isNotEmpty => _named(
            'photo away',
            'DELETE',
            '$path/${_any(photos)}',
            token,
          ),
          1 => _named('photos turned', 'PUT', '$path/order', token, {
            'ids': photos.reversed.toList(),
          }),
          _ => _named(
            'photo',
            'POST',
            path,
            token,
            null,
            Upload(_smallPicture),
          ),
        };
      case 6 when live.isNotEmpty:
        return _named(
          'report',
          'POST',
          '/api/items/${_any(live)['id']}/reports',
          token,
          {
            'reason': _any(const ['fake', 'rude', 'nonsense']),
          },
        );
      case 13 when live.isNotEmpty && _dice.nextBool():
        return _named(
          'ask',
          'POST',
          '/api/items/${_any(live)['id']}/talk',
          token,
        );
      case 7 || 8 when orders.isNotEmpty:
        final done = [
          for (final order in orders)
            if (order['state'] == 'done') order,
        ];
        final order = _any(done.isEmpty ? orders : done);
        return _named(
          'review',
          'POST',
          '/api/orders/${order['id']}/review',
          token,
          {'stars': 1 + _dice.nextInt(5), 'words': 'Fine'},
        );
      case 9 when tokens.length > 8:
        return _named('sign out', 'DELETE', '/api/sessions/current', token);
      case 10 when orders.isNotEmpty:
        // Most sellers of the start have no password. The demo can be them.
        final person = _any(orders)[_any(const ['buyer', 'seller'])]! as Json;
        return _named('be', 'POST', '/api/demo/as', token, {
          'memberId': person['id'],
        });
      case 10 || 11:
        return _named('come back', 'POST', '/api/sessions', token, {
          'email': 'p${_dice.nextInt(3)}@example.test',
          'password': _dice.nextInt(4) == 0 ? 'wrong words 1' : _password,
          'keep': 'token',
        });
      case 12 when tokens.length > 8 && _dice.nextInt(3) > 0:
        return _named('leave', 'POST', '/api/me/close', token, {
          'password': _password,
        });
      case 13 when _dice.nextInt(4) == 0:
        return _named('skip', 'POST', '/api/demo/skip', token, {
          'hours': _dice.nextInt(60),
        });
      case 12 || 13 when tokens.length < 14:
        return _named('join', 'POST', '/api/members', token, {
          'email': 'n${++_key}@example.test',
          'password': _password,
          'name': 'New $_key',
          'keep': 'token',
        });
    }
    _doing = 'deal';
    return super._step();
  }

  /// The next step of an order, done by the one whose turn it is. With so many
  /// people coming and going hardly a sale would come to its end by itself.
  Call? _goOn() {
    final steps = [
      for (final token in tokens)
        for (final side in const ['buying', 'selling'])
          for (final order in _list(
            token,
            '/api/me/orders?side=$side',
            'orders',
          ))
            for (final what in const ['pay', 'send', 'problem', 'right'])
              if ((order['can']! as List<Object?>).contains(what)) ...[
                (token, what, order['id']),
                if (order['state'] == 'problem')
                  (token, 'problem/photos', order['id']),
              ],
    ];
    if (steps.isEmpty) {
      return null;
    }
    final (token, what, id) = _any(steps);
    if (what == 'problem/photos') {
      return _named(
        'problem photo',
        'POST',
        '/api/orders/$id/$what',
        token,
        null,
        Upload(_smallPicture),
      );
    }
    return _named(what, 'POST', '/api/orders/$id/$what', token, {
      'card': 'good',
      'address': {'name': 'A', 'street': 'B', 'town': 'C', 'country': 'D'},
      'tracking': 'T',
      'reason': 'fake',
      'words': 'It is plastic',
    });
  }

  @override
  (Call, Answer) act() {
    final (call, answer) = super.act();
    if (answer.status < 300) {
      done.update(_doing, (count) => count + 1, ifAbsent: () => 1);
      if (answer.json case {'token': final String token}) {
        tokens.add(token);
      }
      if (_doing == 'sign out' || _doing == 'leave') {
        final gone = call.token!;
        expect(_get(gone, '/api/me').status, 401);
        tokens.removeWhere((one) => _get(one, '/api/me').status == 401);
        expect(tokens, isNot(contains(gone)));
      }
      if (_doing == 'join') {
        _bring(tokens.last);
      }
    }
    checkDoors();
    return (call, answer);
  }

  Answer _get(String token, String path) =>
      shop.answer(Call('GET', path, token: token));

  /// Nobody sees an order, a talk or a wallet of somebody else, a thing is in
  /// one open order only, and no order has a stranger's address.
  void checkDoors() {
    final token = _any(tokens);
    final me = _get(token, '/api/me').json! as Json;
    final other = _any(tokens);
    final talks = _list(other, '/api/me/talks', 'talks');
    for (final talk in talks) {
      final isMine = [
        talk['buyer'],
        talk['seller'],
      ].any((one) => (one! as Json)['id'] == me['id']);
      final seen = _get(token, '/api/talks/${talk['id']}');
      if (!isMine) {
        expect(seen.status, anyOf(401, 404));
      }
    }
    final open = <Object?, String>{};
    for (final one in tokens) {
      for (final order in _list(one, '/api/me/orders?side=buying', 'orders')) {
        final id = order['id']! as String;
        final state = order['state']! as String;
        if (const {'to_pay', 'held', 'sent', 'problem'}.contains(state)) {
          final item = (order['item']! as Json)['id'];
          expect(open.putIfAbsent(item, () => id), id, reason: 'sold twice');
        }
        final isMine = [
          order['buyer'],
          order['seller'],
        ].any((person) => (person! as Json)['id'] == me['id']);
        if (!isMine) {
          expect(_get(token, '/api/orders/$id').status, anyOf(401, 404));
          expect(_get(token, '/api/orders/$id/trust').status, anyOf(401, 404));
        }
      }
    }
  }
}

/// The head of a picture of 512 by 256.
final Uint8List _smallPicture = Uint8List(33)
  ..setAll(0, [0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10, 0, 0, 0, 13])
  ..setAll(12, ascii.encode('IHDR'))
  ..setAll(16, [0, 0, 2, 0, 0, 0, 1, 0]);

void main() {
  for (final seed in [1, 2, 3, 4, 5, 6]) {
    test('1500 wild steps lose no cent (crowd $seed)', () async {
      final clock = TestClock();
      final journal = MemoryJournal();
      final shop = await openShop(clock: clock, journal: journal);
      final crowd = Crowd(shop, clock, seed)..arrive();
      for (var i = 0; i < 1500; i++) {
        crowd.act();
      }
      // The crowd really did things, and was really refused.
      expect(crowd.answers[200], greaterThan(50));
      expect(crowd.answers[201], greaterThan(50));
      expect(crowd.answers[409], greaterThan(20));

      // Closed and opened again, everything is as it was.
      await shop.written;
      final seen = crowd.look();
      final again = await openShop(
        clock: clock,
        journal: journal,
        seed: 'another seed that must not be used',
      );
      final late = Crowd(again, clock, 0)..tokens.addAll(crowd.tokens);
      expect(late.look(), seen);
    });
  }

  test('whole streets, closed and opened in between', () async {
    final done = <String, int>{};
    for (final seed in [11, 12, 13, 14]) {
      final clock = TestClock();
      final journal = MemoryJournal();
      final street = Street(
        await openShop(clock: clock, journal: journal),
        clock,
        seed,
        done,
      )..arrive();
      for (var i = 1; i <= 1050; i++) {
        street.act();
        if (i % 150 == 0) {
          // The app is closed here, and the same people go on afterwards.
          await street.shop.written;
          final seen = street.look();
          street.shop = await openShop(clock: clock, journal: journal);
          expect(street.look(), seen, reason: 'street $seed, $i steps');
        }
      }
    }
    for (final act in const [
      'deal', 'write', 'read', 'photo', 'photo away', 'photos turned', //
      'report', 'ask', 'sign out', 'come back', 'be', 'join', 'leave', 'skip',
      'pay', 'send', 'problem', 'right', 'review', 'problem photo',
    ]) {
      expect(done[act] ?? 0, greaterThan(2), reason: act);
    }
  });
}
