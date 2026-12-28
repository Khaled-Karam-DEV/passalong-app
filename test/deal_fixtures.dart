import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/deals.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';

import 'test_fixtures.dart';

const String talkId = '44444444-4444-4444-8444-444444444444';
const String orderId = '55555555-5555-4555-8555-555555555555';
const String offerId = '66666666-6666-4666-8666-666666666666';
const String itemId = '33333333-3333-3333-3333-333333333331';

typedef Json = Map<String, Object?>;

Json person(String name) => <String, Object?>{
  'id':
      '77777777-7777-4777-8777-${name.hashCode.abs().toString().padLeft(12, '0').substring(0, 12)}',
  'name': name,
  'town': 'Bristol',
};

Json itemShort({String state = 'live'}) => <String, Object?>{
  'id': itemId,
  'title': 'Brass kettle from my grandmother',
  'price': 4000,
  'state': state,
};

Json offerJson({
  String state = 'open',
  int amount = 3000,
  String side = 'selling',
  List<String> can = const <String>['accept', 'decline', 'counter'],
}) => <String, Object?>{
  'id': offerId,
  'item': itemShort(),
  'buyer': person('Omar'),
  'seller': person('Nadia'),
  'madeBy': 'buyer',
  'side': side,
  'amount': amount,
  'state': state,
  'createdAt': '2026-01-20T10:00:00Z',
  'expiresAt': '2026-01-22T10:00:00Z',
  'can': can,
};

/// Ids grow with time, as the ones of the server.
String messageId(int number) =>
    '01900000-0000-7000-8000-${number.toString().padLeft(12, '0')}';

Json messageJson(
  int number, {
  String body = 'Is it still there?',
  bool mine = false,
  String? clientId,
  Json? offer,
  String? orderKind,
}) => <String, Object?>{
  'id': messageId(number),
  'talkId': talkId,
  'kind': offer != null
      ? 'offer'
      : orderKind != null
      ? 'order'
      : 'text',
  'at': '2026-01-20T10:00:00Z',
  'mine': mine,
  'clientId': ?clientId,
  if (offer == null && orderKind == null) 'body': body,
  'offer': ?offer,
  if (orderKind != null)
    'order': <String, Object?>{'id': orderId, 'kind': orderKind},
};

Json talkJson({
  String side = 'selling',
  int unread = 2,
  bool withOrder = false,
  String otherName = 'Omar',
}) => <String, Object?>{
  'id': talkId,
  'item': itemShort(),
  'buyer': side == 'selling' ? person(otherName) : person('Omar'),
  'seller': side == 'buying' ? person(otherName) : person('Nadia'),
  'side': side,
  'lastAt': '2026-01-20T10:00:00Z',
  'last': messageJson(3),
  'unread': unread,
  if (withOrder) 'orderId': orderId,
};

Json orderJson({
  String state = 'to_pay',
  String side = 'buying',
  int postage = 450,
  int version = 1,
  List<String> can = const <String>['pay', 'cancel'],
}) => <String, Object?>{
  'id': orderId,
  'item': itemShort(state: 'reserved'),
  'buyer': person('Omar'),
  'seller': person('Nadia'),
  'side': side,
  'state': state,
  'price': 4000,
  'postage': postage,
  'fee': 250,
  'total': 4250 + postage,
  'refunded': 0,
  if (state != 'to_pay' && postage > 0)
    'address': <String, Object?>{
      'name': 'Omar Example',
      'street': '12 Invented Street',
      'town': 'Alexandria',
      'country': 'Egypt',
    },
  if (state == 'sent' || state == 'done') 'tracking': 'EG 123 456',
  'version': version,
  'createdAt': '2026-01-20T10:00:00Z',
  'payBy': '2026-01-20T10:30:00Z',
  if (state != 'to_pay') 'paidAt': '2026-01-20T10:10:00Z',
  if (state != 'to_pay') 'sendBy': '2026-01-25T10:10:00Z',
  if (state == 'sent' || state == 'done') 'sentAt': '2026-01-21T10:10:00Z',
  if (state == 'sent' || state == 'done') 'settleBy': '2026-01-28T10:10:00Z',
  'events': <Object?>[
    <String, Object?>{
      'at': '2026-01-20T10:00:00Z',
      'actor': 'buyer',
      'kind': 'began',
    },
    if (state != 'to_pay')
      <String, Object?>{
        'at': '2026-01-20T10:10:00Z',
        'actor': 'buyer',
        'kind': 'paid',
      },
  ],
  'can': can,
};

Json troubleJson({String state = 'open', String? decision}) =>
    <String, Object?>{
      'reason': 'damaged',
      'words': 'The foot is bent',
      'photos': <Object?>[],
      'state': state,
      'at': '2026-01-22T10:00:00Z',
      'canAddPhotos': state == 'open',
      if (decision != null) ...<String, Object?>{
        'decision': decision,
        'refund': 1000,
        'note': 'A bent foot is a part of the price',
        'closedAt': '2026-01-23T10:00:00Z',
      },
    };

Json reviewJson({int stars = 4, String words = 'Bent, but honest about it'}) =>
    <String, Object?>{
      'stars': stars,
      'words': words,
      'at': '2026-01-24T10:00:00Z',
      'by': person('Omar'),
      'side': 'buying',
    };

Json trustJson({
  Json? trouble,
  Json? mine,
  Json? theirs,
  bool canReview = false,
}) => <String, Object?>{
  'orderId': orderId,
  'trouble': ?trouble,
  'mine': ?mine,
  'theirs': ?theirs,
  'canReview': canReview,
  if (canReview || mine != null) 'reviewUntil': '2026-02-07T10:00:00Z',
};

/// A server in the memory. It remembers what it was asked and can be cut off.
class FakeServer {
  bool offline = false;
  bool liveAnswers = false;
  final List<http.Request> asked = <http.Request>[];
  final Map<String, FutureOr<http.Response> Function(http.Request)> answers =
      <String, FutureOr<http.Response> Function(http.Request)>{};
  final List<StreamController<List<int>>> lines =
      <StreamController<List<int>>>[];

  List<http.Request> askedFor(String method, String path) => asked
      .where((http.Request r) => r.method == method && r.url.path == path)
      .toList();

  void tell(Json event) => lines.last.add(
    utf8.encode('event: change\ndata: ${jsonEncode(event)}\n\n'),
  );

  late final http.Client client = MockClient.streaming((
    http.BaseRequest base,
    http.ByteStream bytes,
  ) async {
    if (offline) {
      throw http.ClientException('No signal', base.url);
    }
    if (base.url.path == '/api/me/live' && liveAnswers) {
      final line = StreamController<List<int>>();
      lines.add(line);
      return http.StreamedResponse(line.stream, 200);
    }
    final request = http.Request(base.method, base.url)
      ..headers.addAll(base.headers)
      ..bodyBytes = await bytes.toBytes();
    asked.add(request);
    final answer = answers['${base.method} ${base.url.path}'];
    final response = answer == null ? _usual(request) : await answer(request);
    return http.StreamedResponse(
      Stream<List<int>>.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  });

  http.Response _usual(http.Request request) {
    return switch ('${request.method} ${request.url.path}') {
      'GET /api/rules' => jsonOk(sampleRulesMap(demo: true)),
      'GET /api/categories' => jsonOk(sampleCategoriesMap()),
      'GET /api/me' => jsonOk(sampleMeMap()),
      'GET /api/me/counts' => jsonOk(<String, Object?>{'talks': 3, 'news': 1}),
      'GET /api/items/$itemId' => jsonOk(sampleItemMap()),
      'GET /api/me/talks' => jsonOk(<String, Object?>{
        'talks': <Object?>[talkJson()],
      }),
      'POST /api/items/$itemId/talk' ||
      'GET /api/talks/$talkId' => jsonOk(talkJson(withOrder: true)),
      'GET /api/talks/$talkId/messages' => jsonOk(<String, Object?>{
        'messages': <Object?>[
          messageJson(4, orderKind: 'began'),
          messageJson(3, offer: offerJson()),
          messageJson(2, body: 'Yes, and it whistles well', mine: true),
          messageJson(1),
        ],
        'next': 'older',
      }),
      'PUT /api/talks/$talkId/seen' ||
      'PUT /api/me/news/seen' => http.Response('', 204),
      'GET /api/orders/$orderId' => jsonOk(orderJson()),
      'GET /api/orders/$orderId/trust' => jsonOk(trustJson()),
      'GET /api/me/saved' => jsonOk(<String, Object?>{
        'items': <Object?>[sampleItemCardMap()],
      }),
      'GET /api/me/orders' => jsonOk(<String, Object?>{
        'orders': <Object?>[orderJson()],
      }),
      'GET /api/me/wallet' => jsonOk(<String, Object?>{
        'free': 12345,
        'held': 4450,
        'lines': <Object?>[
          <String, Object?>{
            'at': '2026-01-20T10:00:00Z',
            'kind': 'settle',
            'amount': 13345,
            'orderId': orderId,
          },
          <String, Object?>{
            'at': '2026-01-21T10:00:00Z',
            'kind': 'payout',
            'amount': -1000,
          },
        ],
      }),
      'GET /api/me/news' => jsonOk(<String, Object?>{
        'news': <Object?>[
          <String, Object?>{
            'id': messageId(9),
            'kind': 'offer_made',
            'at': '2026-01-20T10:00:00Z',
            'seen': false,
            'item': itemShort(),
            'person': person('Omar'),
            'amount': 3000,
            'talkId': talkId,
          },
          <String, Object?>{
            'id': messageId(8),
            'kind': 'something_newer',
            'at': '2026-01-20T10:00:00Z',
            'seen': true,
            'item': itemShort(),
          },
        ],
      }),
      _ => jsonProblem(404, 'not_found'),
    };
  }
}

/// Somebody signed in, with a fake server behind. The line stays closed
/// unless [live], because an open one holds a clock.
Future<Deals> makeDeals(
  FakeServer server, {
  bool live = false,
  MemoryCache? cache,
}) async {
  final kept = cache ?? MemoryCache();
  final api = Api(baseUrl: 'http://example.test', client: server.client);
  final session = Session(
    api: api,
    tokenStore: MemoryTokenStore('tok-123'),
    cache: kept,
  );
  final shop = Shop(api: api, session: session, cache: kept);
  server.liveAnswers = live;
  final deals = Deals(shop: shop)..setInFront(live);
  await session.restore();
  await shop.loadRules();
  await shop.loadCategories();
  await deals.loadCounts();
  return deals;
}

void endDeals(Deals deals) {
  deals.dispose();
  deals.shop.dispose();
  deals.shop.session.dispose();
}

/// Deals over a shop that a test made itself, without the open line.
Deals quietDeals(Shop shop) {
  final deals = Deals(shop: shop)..setInFront(false);
  addTearDown(deals.dispose);
  return deals;
}
