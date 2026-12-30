import 'dart:async';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market.dart' show Call;
import 'package:passalong/data/deals.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/demo/demo_page.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/news_page.dart';
import 'package:passalong/pages/order_page.dart';
import 'package:passalong/pages/orders_page.dart';
import 'package:passalong/pages/pay_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/pages/reviews_page.dart';
import 'package:passalong/pages/saved_page.dart';
import 'package:passalong/pages/search_page.dart';
import 'package:passalong/pages/sign_in_page.dart';
import 'package:passalong/pages/start_page.dart';
import 'package:passalong/pages/talk_page.dart';
import 'package:passalong/pages/wallet_page.dart';

import 'visit.dart';

typedef Json = Map<String, Object?>;

const String chair = 'Mustard armchair, 1960s';
const String endlessWord =
    'Averyverylongwordwithoutanyspacethatdoesnotfitintooneline';

/// Opens every page of the demo, one after the other.
class Walk {
  Walk(this.visit);

  final Visit visit;
  int _key = 0;

  /// How many pictures of 16 ms a page needed until it stood still.
  final Map<String, int> pictures = <String, int>{};

  WidgetTester get _tester => visit.tester;
  StartPage get _start =>
      _tester.widget<StartPage>(find.byType(StartPage, skipOffstage: false));
  Deals get _deals => _start.deals;

  /// What somebody does on another phone.
  Json _does(
    String person,
    String method,
    String path, [
    Object? body,
    Map<String, String> query = const <String, String>{},
  ]) {
    final market = visit.demo.market;
    final token =
        (market
                    .answer(
                      Call(
                        'POST',
                        '/api/demo/sessions',
                        body: <String, Object?>{
                          'person': person,
                          'keep': 'token',
                        },
                      ),
                    )
                    .json!
                as Json)['token']!
            as String;
    final answer = market.answer(
      Call(
        method,
        path,
        query: query,
        token: token,
        key: 'walk-key-${++_key}',
        body: body,
      ),
    );
    expect(answer.status, lessThan(300), reason: '$path ${answer.json}');
    return answer.json as Json? ?? const <String, Object?>{};
  }

  String thingCalled(String title) {
    String? next;
    do {
      final page = _does('buyer', 'GET', '/api/items', null, <String, String>{
        'cursor': ?next,
      });
      for (final one in page['items']! as List<Object?>) {
        if ((one! as Json)['title'] == title) {
          return (one as Json)['id']! as String;
        }
      }
      next = page['next'] as String?;
    } while (next != null);
    throw StateError('Nothing is called $title');
  }

  /// Somebody writes, while another one looks at something else.
  void says(String person, String talk, String words) => _does(
    person,
    'POST',
    '/api/talks/$talk/messages',
    <String, Object?>{'clientId': 'walk-says-${++_key}', 'body': words},
  );

  int unread(String person) =>
      _does(person, 'GET', '/api/me/counts')['talks']! as int;

  void saves(String person, String thing) =>
      _does(person, 'PUT', '/api/items/$thing/saved');

  String talk() {
    final id = thingCalled('Round rattan mirror');
    final talk = _does('buyer', 'POST', '/api/items/$id/talk')['id']! as String;
    for (final (index, (who, body)) in const <(String, String)>[
      ('buyer', 'Hello! Is the mirror still there? I would come on Friday.'),
      ('seller', 'Yes, it is. No scratch.'),
      ('buyer', 'هل يمكن أن نلتقي في القاهرة؟'),
      ('seller', endlessWord),
    ].indexed) {
      _does(who, 'POST', '/api/talks/$talk/messages', <String, Object?>{
        'clientId': 'walk-$index',
        'body': body,
      });
    }
    _does('buyer', 'POST', '/api/items/$id/offers', <String, Object?>{
      'amount': 3000,
    });
    return talk;
  }

  /// A thing of Nadia goes to Omar, up to [until].
  String order(String title, String until) {
    final id = thingCalled(title);
    final order =
        _does('buyer', 'POST', '/api/items/$id/orders')['id']! as String;
    void step(String who, String what, [Object? body]) =>
        _does(who, 'POST', '/api/orders/$order/$what', body);
    if (until == 'new') {
      return order;
    }
    step('buyer', 'pay', <String, Object?>{
      'card': 'good',
      'address': <String, Object?>{
        'name': 'Omar Abdelrahman Mahmoud Haddad',
        'street': '1234 Old Harbour Road, second floor, door on the left',
        'town': 'Alexandria',
        'postcode': '21500',
        'country': 'Egypt',
      },
    });
    if (until == 'paid') {
      return order;
    }
    step('seller', 'send', <String, Object?>{'tracking': 'EG 123 456 789 000'});
    if (until == 'problem') {
      step('buyer', 'problem', <String, Object?>{
        'reason': 'damaged',
        'words': 'The frame is broken on one side.',
      });
    } else if (until == 'done') {
      step('buyer', 'right');
      step('buyer', 'review', <String, Object?>{'stars': 5, 'words': 'Lovely'});
      step('seller', 'review', <String, Object?>{'stars': 4, 'words': 'شكرا'});
    }
    return order;
  }

  Future<void> _tab(int index) async {
    final texts = visit.texts;
    final name = <String>[
      texts.navLookAround,
      texts.navPutUp,
      texts.navTalks,
      texts.navMine,
    ][index];
    await _tester.tap(find.text(name).last);
    await _tester.pumpAndSettle();
  }

  /// Calls [look] on every page, with a name for it.
  Future<void> everywhere(Future<void> Function(String page) look) async {
    final texts = visit.texts;
    final shop = _start.shop;
    final session = _start.session;
    final photos = _start.photoPicker;
    final navigator = _tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );

    Future<void> on(
      String name,
      Widget page, [
      Future<void> Function()? then,
    ]) async {
      unawaited(
        navigator.push<void>(
          MaterialPageRoute<void>(builder: (BuildContext context) => page),
        ),
      );
      pictures[name] = await _tester.pumpAndSettle(
        const Duration(milliseconds: 16),
      );
      await look(name);
      if (then != null) {
        await then();
      }
      navigator.popUntil((Route<void> route) => route.isFirst);
      await _tester.pumpAndSettle();
    }

    Future<void> press(Finder finder) => visit.press(finder);

    for (final (index, name) in const <String>[
      'first page',
      'put up',
      'talks',
      'mine',
    ].indexed) {
      await _tab(index);
      await look('$name, signed out');
    }
    await _tab(0);
    await on('sign in', SignInPage(session: session, shop: shop));
    await on(
      'join',
      SignInPage(session: session, shop: shop, initialJoin: true),
      () async {
        await press(find.byType(FilledButton).last);
        await look('join, nothing written');
      },
    );
    await on('demo', const DemoPage());

    final mirror = order('Round rattan mirror', 'new');
    saves('buyer', thingCalled(chair));
    final chairOrder = order(chair, 'done');
    await session.demoSignIn(DemoPersonKind.buyer);
    await _tester.pumpAndSettle();
    await look('first page');
    await on(
      'pay',
      PayPage(deals: _deals, order: await _deals.order(mirror)),
      () async {
        await visit.scrollTo(find.byType(FilledButton));
        await look('pay, nothing written');
      },
    );
    for (final who in DemoPersonKind.values.take(2)) {
      await session.demoSignIn(who);
      await _tester.pumpAndSettle();
      for (final (id, state) in <(String, String)>[
        (mirror, 'to pay'),
        (chairOrder, 'done'),
      ]) {
        await on(
          'order $state, ${who.wire}',
          OrderPage(deals: _deals, orderId: id, withTalk: true),
        );
      }
    }
    _does('buyer', 'POST', '/api/orders/$mirror/cancel');
    for (final state in const <String>['paid', 'sent', 'problem']) {
      final id = order('Round rattan mirror', state);
      for (final who in DemoPersonKind.values.take(2)) {
        await session.demoSignIn(who);
        await _tester.pumpAndSettle();
        await on(
          'order $state, ${who.wire}',
          OrderPage(deals: _deals, orderId: id, withTalk: true),
          state != 'sent' || who != DemoPersonKind.buyer
              ? null
              : () async {
                  await press(
                    find.widgetWithText(FilledButton, texts.orderRight),
                  );
                  await look('order, are you sure');
                  await press(find.text(texts.cancel));
                  await press(find.text(texts.troubleStart));
                  await press(find.byType(FilledButton).last);
                  await look('problem, nothing written');
                },
        );
        await on('orders, ${who.wire}', OrdersPage(deals: _deals));
        await on('news, ${who.wire}', NewsPage(deals: _deals));
      }
      if (state == 'paid') {
        _does('seller', 'POST', '/api/orders/$id/cancel');
      } else if (state == 'sent') {
        _does('buyer', 'POST', '/api/orders/$id/problem', <String, Object?>{
          'reason': 'fake',
          'words': 'It is plastic',
        });
        _does('buyer', 'POST', '/api/demo/decide', <String, Object?>{
          'orderId': id,
          'decision': 'all',
        });
        await _putUpAgain(id);
      } else {
        _does('buyer', 'POST', '/api/demo/decide', <String, Object?>{
          'orderId': id,
          'decision': 'all',
        });
        await _putUpAgain(id);
      }
    }

    final talkId = talk();
    for (final who in DemoPersonKind.values.take(2)) {
      await session.demoSignIn(who);
      await _tester.pumpAndSettle();
      await on('talk, ${who.wire}', TalkPage(deals: _deals, talkId: talkId));
      await _tab(2);
      await look('talks, ${who.wire}');
      await _tab(3);
      await look('mine, ${who.wire}');
      await _tab(0);
    }
    // Nadia is here now, the seller.
    await on('wallet', WalletPage(deals: _deals));
    final own = await shop.getItem(thingCalled('Round rattan mirror'));
    await on(
      'own thing',
      ItemPage(itemId: own.id, shop: shop, photoPicker: photos),
    );
    await on(
      'change a thing',
      PutUpPage(shop: shop, photoPicker: photos, editingItem: own),
    );
    await on('reviews', ReviewsPage(api: _deals.api, person: own.seller));

    await session.demoSignIn(DemoPersonKind.buyer);
    await _tester.pumpAndSettle();
    await _tab(1);
    await press(find.byType(FilledButton).last);
    await look('put up, nothing written');
    await _tab(0);
    await on(
      'thing',
      ItemPage(itemId: own.id, shop: shop, photoPicker: photos),
    );
    final lamp = thingCalled('Brass desk lamp');
    await on(
      'thing, another price',
      ItemPage(itemId: lamp, shop: shop, photoPicker: photos),
      () async {
        await press(find.text(texts.buySayPrice));
        await _tester.enterText(find.byType(TextField).first, '1');
        await press(find.text(texts.buySendPrice));
        await look('thing, price too low');
        await press(find.text(texts.buyNever));
        await press(find.text(texts.reportStart));
        await look('report a thing');
      },
    );
    // The chair is there too, and it is sold.
    saves('buyer', lamp);
    await on('saved', SavedPage(shop: shop, photoPicker: photos));
    await on(
      'search',
      SearchPage(
        shop: shop,
        photoPicker: photos,
        initialQuery: const SearchQuery(q: 'a'),
      ),
      () async {
        await press(find.byTooltip(texts.filters));
        await look('filters');
      },
    );
    await on(
      'search, nothing found',
      SearchPage(
        shop: shop,
        photoPicker: photos,
        initialQuery: const SearchQuery(q: 'zebra crossing'),
      ),
    );
  }

  Future<void> _putUpAgain(String order) async {
    final item = _does('seller', 'GET', '/api/orders/$order')['item']! as Json;
    _does('seller', 'POST', '/api/items/${item['id']}/publish');
  }
}
