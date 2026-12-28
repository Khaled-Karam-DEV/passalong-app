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

  final Market shop;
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
  void _bring() {
    final token = _any(tokens);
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

  void act() {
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
}
