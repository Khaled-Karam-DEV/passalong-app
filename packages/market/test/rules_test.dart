import 'dart:convert';

import 'package:market/market.dart';
import 'package:test/test.dart';

import 'shop.dart';

typedef Json = Map<String, Object?>;

/// Short words for the tests: who asks for what.
class Desk {
  Desk(this.shop, this.clock);

  static Future<Desk> open({Journal? journal, TestClock? clock}) async {
    final time = clock ?? TestClock();
    return Desk(await openShop(clock: time, journal: journal), time);
  }

  final Market shop;
  final TestClock clock;
  int _key = 0;

  String signIn(String person) =>
      _read(
            shop.answer(
              Call(
                'POST',
                '/api/demo/sessions',
                body: {'person': person, 'keep': 'token'},
              ),
            ),
            201,
          )['token']!
          as String;

  Json ask(
    String token,
    String method,
    String path, {
    Object? body,
    int status = 200,
    String? key,
  }) {
    final uri = Uri.parse(path);
    return _read(
      shop.answer(
        Call(
          method,
          uri.path,
          query: uri.queryParameters,
          token: token,
          key: key ?? 'key-number-${_key++}',
          body: body,
        ),
      ),
      status,
    );
  }

  static Json _read(Answer answer, int status) {
    expect(answer.status, status, reason: jsonEncode(answer.json));
    return answer.json as Json? ?? const {};
  }

  Json find(String words) =>
      ((ask(
                    '',
                    'GET',
                    '/api/items?q=${Uri.encodeQueryComponent(words)}',
                  )['items']!
                  as List<Object?>)
              .first!
          as Json);

  Json order(String token, String id) => ask(token, 'GET', '/api/orders/$id');

  String join(String name) =>
      ask(
            '',
            'POST',
            '/api/members',
            body: {
              'email': '$name@example.test',
              'password': 'long enough 1',
              'name': name,
              'keep': 'token',
            },
            status: 201,
          )['token']!
          as String;

  Answer upload(String token, String path) => shop.answer(
    Call(
      'POST',
      path,
      token: token,
      key: 'key-number-${_key++}',
      upload: Upload(lamp),
    ),
  );

  /// A thing of [seller] that is for sale.
  Json putUp(String seller, {required int price, int postage = 0}) {
    final id = ask(
      seller,
      'POST',
      '/api/items',
      body: {
        'title': 'Odd lamp',
        'category': 'home',
        'condition': 'good',
        'price': price,
        'postage': postage,
      },
      status: 201,
    )['id'];
    expect(upload(seller, '/api/items/$id/photos').status, 201);
    return ask(seller, 'POST', '/api/items/$id/publish');
  }

  /// Omar buys the mirror of Nadia and pays.
  ({String buyer, String seller, String id}) paidOrder() {
    final buyer = signIn('buyer');
    final seller = signIn('seller');
    final item = find('rattan mirror')['id'];
    final id =
        ask(buyer, 'POST', '/api/items/$item/orders', status: 201)['id']!
            as String;
    ask(buyer, 'POST', '/api/orders/$id/pay', body: good);
    return (buyer: buyer, seller: seller, id: id);
  }
}

const Json good = {
  'card': 'good',
  'address': {
    'name': 'Omar',
    'street': '1 Test Road',
    'town': 'Alexandria',
    'country': 'Egypt',
  },
};

void main() {
  test('the demo begins with right books, one problem and few news', () async {
    final desk = await Desk.open();
    final books = desk.shop.ledger.balances;
    expect(books.values.reduce((a, b) => a + b), 0);
    expect(desk.shop.ledger.transfers, hasLength(9));

    final omar = desk.signIn('buyer');
    expect(desk.ask(omar, 'GET', '/api/me/counts'), {'talks': 0, 'news': 0});
    final first = desk.ask(omar, 'GET', '/api/items');
    expect(first['items'], hasLength(greaterThan(18)));
    // No time of the start lies in the future.
    final now = desk.clock.at;
    for (final transfer in desk.shop.ledger.transfers) {
      expect(transfer.at.isAfter(now), isFalse);
    }
  });

  test('nobody pays: after 30 minutes the thing is free again', () async {
    final desk = await Desk.open();
    final omar = desk.signIn('buyer');
    final item = desk.find('rattan mirror')['id'];
    final id =
        desk.ask(omar, 'POST', '/api/items/$item/orders', status: 201)['id']!
            as String;
    desk.clock.pass(const Duration(minutes: 29, seconds: 59));
    expect(desk.order(omar, id)['state'], 'to_pay');
    desk.clock.pass(const Duration(seconds: 1));
    final gone = desk.order(omar, id);
    expect(gone['state'], 'cancelled');
    expect(
      (gone['events']! as List<Object?>).last,
      containsPair('actor', 'clock'),
    );
    expect(desk.ask(omar, 'GET', '/api/items/$item')['state'], 'live');
    desk.ask(omar, 'POST', '/api/orders/$id/pay', body: good, status: 409);
  });

  test('not sent in 5 days: the buyer gets every cent back', () async {
    final desk = await Desk.open();
    final deal = desk.paidOrder();
    final total = desk.order(deal.buyer, deal.id)['total']! as int;
    expect(desk.shop.ledger.balance(Ledger.hold(deal.id)), total);
    desk.clock.pass(const Duration(days: 5));
    final order = desk.order(deal.buyer, deal.id);
    expect(order['state'], 'cancelled');
    expect(order['refunded'], total);
    expect(desk.shop.ledger.balance(Ledger.hold(deal.id)), 0);
  });

  test('sent and silent: after 7 days the seller is paid', () async {
    final desk = await Desk.open();
    final deal = desk.paidOrder();
    final before = desk.ask(deal.seller, 'GET', '/api/me/wallet');
    desk.ask(
      deal.seller,
      'POST',
      '/api/orders/${deal.id}/send',
      body: {'tracking': 'A 1'},
    );
    desk.clock.pass(const Duration(days: 7));
    final order = desk.order(deal.seller, deal.id);
    expect(order['state'], 'done');
    expect(order.containsKey('address'), isFalse);
    final after = desk.ask(deal.seller, 'GET', '/api/me/wallet');
    expect(
      after['free'],
      (before['free']! as int) +
          (order['price']! as int) +
          (order['postage']! as int),
    );
    expect(after['held'], (before['held']! as int) - 3500 - 900);
  });

  test('a problem stops the clock until somebody decides', () async {
    final desk = await Desk.open();
    final deal = desk.paidOrder();
    final path = '/api/orders/${deal.id}';
    desk.ask(deal.seller, 'POST', '$path/send', body: {'tracking': ''});
    desk.ask(
      deal.buyer,
      'POST',
      '$path/problem',
      body: {'reason': 'fake', 'words': 'It is plastic'},
    );
    desk.clock.pass(const Duration(days: 60));
    expect(desk.order(deal.buyer, deal.id)['state'], 'problem');
    desk.ask(
      deal.buyer,
      'POST',
      '/api/demo/decide',
      body: {'orderId': deal.id, 'decision': 'all'},
      status: 204,
    );
    final order = desk.order(deal.buyer, deal.id);
    expect(order['state'], 'refunded');
    expect(order['refunded'], order['total']);
    final trust = desk.ask(deal.buyer, 'GET', '$path/trust');
    expect(trust['trouble'], containsPair('decision', 'all'));
    expect(desk.shop.ledger.balance(Ledger.hold(deal.id)), 0);
    expect(desk.shop.ledger.transfers.last.lines, {
      Ledger.hold(deal.id): -(order['total']! as int),
      Ledger.outside: order['total'],
    });
  });

  test('an offer ends after 48 hours, each deadline at its own time', () async {
    final desk = await Desk.open();
    final omar = desk.signIn('buyer');
    final item = desk.find('rattan mirror')['id'];
    final offer = desk.ask(
      omar,
      'POST',
      '/api/items/$item/offers',
      body: {'amount': 3000},
      status: 201,
    )['id'];
    final deal = desk.find('wool coat')['id'];
    final order =
        desk.ask(omar, 'POST', '/api/items/$deal/orders', status: 201)['id']!
            as String;
    final began = desk.clock.at;
    desk.clock.pass(const Duration(days: 30));
    expect(desk.ask(omar, 'GET', '/api/offers/$offer')['state'], 'expired');
    expect(
      desk.order(omar, order)['closedAt'],
      began.add(const Duration(minutes: 30)).toIso8601String(),
    );
  });

  test('what is due first happens first, whoever was there first', () async {
    final desk = await Desk.open();
    final sent = desk.paidOrder();
    final coat = desk.find('wool coat')['id'];
    final waiting =
        desk.ask(
              sent.buyer,
              'POST',
              '/api/items/$coat/orders',
              status: 201,
            )['id']!
            as String;
    desk.ask(sent.buyer, 'POST', '/api/orders/$waiting/pay', body: good);
    desk.ask(
      sent.seller,
      'POST',
      '/api/orders/${sent.id}/send',
      body: {'tracking': ''},
    );
    // The first order is due on day 7, the second one on day 5.
    desk.clock.pass(const Duration(days: 30));
    expect(desk.order(sent.buyer, sent.id)['state'], 'done');
    expect(desk.order(sent.buyer, waiting)['state'], 'cancelled');
    final last = desk.shop.ledger.transfers.reversed.take(2).toList();
    expect(last.map((one) => one.orderId), [sent.id, waiting]);
    expect(last.first.at.isAfter(last.last.at), isTrue);
  });

  test('days can be skipped, and what is due then happens', () async {
    final desk = await Desk.open();
    final deal = desk.paidOrder();
    desk.ask(
      deal.buyer,
      'POST',
      '/api/demo/skip',
      body: {'hours': 5 * 24},
      status: 204,
    );
    expect(desk.order(deal.buyer, deal.id)['state'], 'cancelled');
    desk.ask(
      deal.buyer,
      'POST',
      '/api/demo/skip',
      body: {'hours': 0},
      status: 400,
    );
  });

  test('five things may wait for their money, not six', () async {
    final desk = await Desk.open();
    final omar = desk.signIn('buyer');
    final all = (desk.ask('', 'GET', '/api/items')['items']! as List<Object?>)
        .cast<Json>()
        .where((card) => card['title'] != 'Over-ear headphones')
        .toList();
    for (final card in all.take(5)) {
      desk.ask(omar, 'POST', '/api/items/${card['id']}/orders', status: 201);
    }
    desk.ask(omar, 'POST', '/api/items/${all[5]['id']}/orders', status: 429);
  });

  test(
    'a review is hidden until both have written or 14 days are over',
    () async {
      final desk = await Desk.open();
      final deal = desk.paidOrder();
      final path = '/api/orders/${deal.id}';
      desk.ask(deal.seller, 'POST', '$path/send', body: {'tracking': ''});
      desk.ask(deal.buyer, 'POST', '$path/right');
      desk.ask(
        deal.buyer,
        'POST',
        '$path/review',
        body: {'stars': 2, 'words': 'Late'},
        status: 201,
      );
      Json seen() => desk.ask(deal.seller, 'GET', '$path/trust');
      expect(seen().containsKey('theirs'), isFalse);
      desk.clock.pass(const Duration(days: 14));
      expect(seen()['theirs'], containsPair('stars', 2));
      desk.ask(
        deal.seller,
        'POST',
        '$path/review',
        body: {'stars': 1},
        status: 409,
      );
    },
  );

  test('strangers see no order, no talk and no photo of a problem', () async {
    final desk = await Desk.open();
    final deal = desk.paidOrder();
    final token = desk.join('x');
    desk.ask(token, 'GET', '/api/orders/${deal.id}', status: 404);
    desk.ask(token, 'GET', '/api/orders/${deal.id}/trust', status: 404);
    desk.ask('nobody', 'GET', '/api/me/wallet', status: 401);
    final talks = desk.ask(deal.buyer, 'GET', '/api/me/talks')['talks'];
    final talk = (talks! as List<Object?>).first! as Json;
    desk.ask(token, 'GET', '/api/talks/${talk['id']}', status: 404);

    final path = '/api/orders/${deal.id}';
    desk.ask(deal.seller, 'POST', '$path/send', body: {'tracking': ''});
    const wrong = {'reason': 'damaged', 'words': 'The glass is broken'};
    // Only the buyer can say so, or a seller could hold the money back.
    desk.ask(deal.seller, 'POST', '$path/problem', body: wrong, status: 409);
    desk.ask(deal.buyer, 'POST', '$path/problem', body: wrong);
    final up = desk.upload(deal.buyer, '$path/problem/photos');
    final trouble = (up.json! as Json)['trouble']! as Json;
    final photo = (trouble['photos']! as List<Object?>).single! as Json;
    int look(String? who) => desk.shop
        .answer(
          Call('GET', '/api/trouble-photos/${photo['id']}/320', token: who),
        )
        .status;
    expect(look(deal.buyer), 200);
    expect(look(deal.seller), 200);
    expect(look(token), 404);
    expect(look(null), 401);
  });

  test('nobody leaves while an order is open', () async {
    final desk = await Desk.open();
    final seller = desk.join('seller');
    final buyer = desk.join('buyer');
    final item = desk.putUp(seller, price: 2000)['id'];
    final id = desk.ask(
      buyer,
      'POST',
      '/api/items/$item/orders',
      status: 201,
    )['id'];
    const password = {'password': 'long enough 1'};
    for (final who in [buyer, seller]) {
      final no = desk.ask(
        who,
        'POST',
        '/api/me/close',
        body: password,
        status: 409,
      );
      expect(no['code'], 'open_orders');
    }
    desk.ask(buyer, 'POST', '/api/orders/$id/cancel');
    for (final who in [buyer, seller]) {
      desk.ask(who, 'POST', '/api/me/close', body: password, status: 204);
    }
  });

  test('an offer lapses with the price and with the postage', () async {
    final desk = await Desk.open();
    final seller = desk.join('seller');
    final buyer = desk.join('buyer');
    var item = desk.putUp(seller, price: 2000, postage: 100);
    final path = '/api/items/${item['id']}';
    for (final (change, state) in [
      ({'description': 'Still the same lamp'}, 'open'),
      ({'postage': 5000}, 'lapsed'),
      ({'price': 2100}, 'lapsed'),
    ]) {
      final offer = desk.ask(
        buyer,
        'POST',
        '$path/offers',
        body: {'amount': 1500},
        status: 201,
      )['id'];
      item = desk.ask(seller, 'PUT', path, body: {...item, ...change});
      expect(
        desk.ask(buyer, 'GET', '/api/offers/$offer')['state'],
        state,
        reason: '$change',
      );
      if (state == 'open') {
        desk.ask(buyer, 'POST', '/api/offers/$offer/withdraw');
      }
    }
  });

  test('an open offer ends when somebody else reserves the thing', () async {
    final desk = await Desk.open();
    final seller = desk.join('seller');
    final buyer = desk.join('buyer');
    final other = desk.join('other');
    final item = desk.putUp(seller, price: 2000)['id'];
    final offer = desk.ask(
      buyer,
      'POST',
      '/api/items/$item/offers',
      body: {'amount': 1500},
      status: 201,
    )['id'];
    final order = desk.ask(
      other,
      'POST',
      '/api/items/$item/orders',
      status: 201,
    )['id'];
    expect(desk.ask(buyer, 'GET', '/api/offers/$offer')['state'], 'lapsed');
    // For sale again, but the old offer does not come back.
    desk.ask(other, 'POST', '/api/orders/$order/cancel');
    expect(desk.ask(buyer, 'GET', '/api/offers/$offer')['state'], 'lapsed');
    desk.ask(seller, 'POST', '/api/offers/$offer/accept', status: 409);
  });

  test('half of an odd price is rounded up', () async {
    final desk = await Desk.open();
    final item = desk.putUp(desk.join('seller'), price: 2001)['id'];
    final buyer = desk.join('buyer');
    final path = '/api/items/$item/offers';
    final low = desk.ask(
      buyer,
      'POST',
      path,
      body: {'amount': 1000},
      status: 422,
    );
    expect(low['code'], 'offer_too_low');
    desk.ask(buyer, 'POST', path, body: {'amount': 1001}, status: 201);
  });

  test('an accepted offer waits 24 hours for the money', () async {
    final desk = await Desk.open();
    final seller = desk.join('seller');
    final buyer = desk.join('buyer');
    final item = desk.putUp(seller, price: 2000)['id'];
    final offer = desk.ask(
      buyer,
      'POST',
      '/api/items/$item/offers',
      body: {'amount': 1500},
      status: 201,
    )['id'];
    final id =
        desk.ask(
              seller,
              'POST',
              '/api/offers/$offer/accept',
              status: 201,
            )['id']!
            as String;
    desk.clock.pass(const Duration(hours: 23, minutes: 59, seconds: 59));
    expect(desk.order(buyer, id)['state'], 'to_pay');
    desk.clock.pass(const Duration(seconds: 1));
    expect(desk.order(buyer, id)['state'], 'cancelled');
  });

  test('nobody keeps a thing by reserving it again and again', () async {
    final desk = await Desk.open();
    final buyer = desk.join('buyer');
    final item = desk.putUp(desk.join('seller'), price: 2000)['id'];
    final path = '/api/items/$item/orders';
    for (var i = 0; i < 2; i++) {
      final id = desk.ask(buyer, 'POST', path, status: 201)['id'];
      desk.ask(buyer, 'POST', '/api/orders/$id/cancel');
    }
    desk.ask(buyer, 'POST', path, status: 429);
    // Others can, and so can this one a day later.
    final other = desk.join('other');
    final id = desk.ask(other, 'POST', path, status: 201)['id'];
    desk.ask(other, 'POST', '/api/orders/$id/cancel');
    desk.clock.pass(const Duration(days: 1, seconds: 1));
    desk.ask(buyer, 'POST', path, status: 201);
  });

  test('a card can be refused ten times for one order', () async {
    final desk = await Desk.open();
    final buyer = desk.join('buyer');
    final item = desk.putUp(desk.join('seller'), price: 2000)['id'];
    final id = desk.ask(
      buyer,
      'POST',
      '/api/items/$item/orders',
      status: 201,
    )['id'];
    final path = '/api/orders/$id/pay';
    for (var i = 0; i < 10; i++) {
      final no = desk.ask(
        buyer,
        'POST',
        path,
        body: {'card': 'refused'},
        status: 402,
      );
      expect(no['code'], 'card_refused');
    }
    desk.ask(buyer, 'POST', path, body: {'card': 'good'}, status: 429);
  });

  test('time goes on after skipped days, and never back', () async {
    final desk = await Desk.open();
    final begun = desk.shop.now;
    final buyer = desk.signIn('buyer');
    desk.ask(buyer, 'POST', '/api/demo/skip', body: {'hours': 24}, status: 204);
    expect(desk.shop.now, begun.add(const Duration(hours: 24)));
    desk.clock.pass(const Duration(hours: 1));
    expect(desk.shop.now, begun.add(const Duration(hours: 25)));
    // The clock of the phone is set back.
    desk.shop.tick();
    desk.clock.pass(const Duration(days: -40));
    desk.shop.tick();
    expect(desk.shop.now, begun.add(const Duration(hours: 25)));
  });

  test('all pages of a long list together hold every row once', () async {
    final desk = await Desk.open();
    final omar = desk.signIn('buyer');
    final item = desk.find('rattan mirror')['id'];
    final talk = desk.ask(omar, 'POST', '/api/items/$item/talk')['id'];
    for (var i = 0; i < 55; i++) {
      desk.ask(
        omar,
        'POST',
        '/api/talks/$talk/messages',
        body: {'clientId': 'message $i', 'body': '$i'},
        status: 201,
      );
    }
    final read = <String>[];
    String? next;
    do {
      final page = desk.ask(
        omar,
        'GET',
        '/api/talks/$talk/messages${next == null ? '' : '?cursor=$next'}',
      );
      read.addAll([
        for (final row in page['messages']! as List<Object?>)
          (row! as Json)['body']! as String,
      ]);
      next = page['next'] as String?;
    } while (next != null);
    expect(read, [for (var i = 54; i >= 0; i--) '$i']);
    desk.ask(omar, 'GET', '/api/me/news?cursor=nonsense', status: 400);
  });

  test('search knows Arabic letters, half words and small mistakes', () async {
    final desk = await Desk.open();
    List<Object?> titles(String words) => [
      for (final row
          in desk.ask(
                '',
                'GET',
                '/api/items?q=${Uri.encodeQueryComponent(words)}',
              )['items']!
              as List<Object?>)
        (row! as Json)['title'],
    ];
    expect(titles('جِيتَار'), ['جيتار كلاسيك للمبتدئين']);
    expect(titles('MIRR'), ['Round rattan mirror']);
    expect(titles('mirorr'), contains('Round rattan mirror'));
    expect(titles('ملابس'), isNotEmpty);
    expect(titles('zzzzqqq'), isEmpty);
    expect(titles('!!!'), isEmpty);
  });
}
