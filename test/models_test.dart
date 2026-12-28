import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/models.dart';

import 'deal_fixtures.dart';
import 'test_fixtures.dart';

void main() {
  group('Rules and Health parsing', () {
    test('parses valid Rules and ignores unknown extra fields', () {
      final raw = sampleRulesMap()..['futureSetting'] = true;
      final rules = Rules.fromJson(raw);
      expect(rules.currency, 'USD');
      expect(rules.priceMin, 100);
      expect(rules.photosMax, 8);
    });

    test('rejects missing required fields and wrong types in Rules', () {
      final missing = sampleRulesMap()..remove('priceMax');
      expect(() => Rules.fromJson(missing), throwsFormatException);

      final floatPrice = sampleRulesMap()..['priceMin'] = 100.5;
      expect(() => Rules.fromJson(floatPrice), throwsFormatException);

      final badHealth = <String, Object?>{'status': 'gone'};
      expect(() => Health.fromJson(badHealth), throwsFormatException);
    });
  });

  group('People parsing', () {
    test('parses Me, AuthSession, Profile, and DemoPeople', () {
      final auth = AuthSession.fromJson(sampleSessionMap());
      expect(auth.token, 'tok-123');
      expect(auth.member.name, 'Nadia');
      expect(auth.member.language, Language.en);

      final profile = Profile.fromJson(<String, Object?>{
        'id': '11111111-1111-1111-1111-111111111111',
        'name': 'Nadia',
        'town': 'Bristol',
        'since': '2025-01-01T00:00:00Z',
        'sold': 4,
        'extra': 'ignored',
      });
      expect(profile.sold, 4);
    });

    test('rejects wrong types in Me', () {
      final bad = sampleMeMap()..['email'] = 42;
      expect(() => Me.fromJson(bad), throwsFormatException);

      final missing = sampleMeMap()..remove('id');
      expect(() => Me.fromJson(missing), throwsFormatException);
    });

    test('skips unknown DemoPerson enum in DemoPeople list', () {
      final raw = <String, Object?>{
        'people': <Object?>[
          <String, Object?>{'person': 'buyer', 'name': 'Sam', 'town': 'Leeds'},
          <String, Object?>{
            'person': 'moderator',
            'name': 'Alex',
            'town': 'York',
          },
        ],
      };
      final demo = DemoPeople.fromJson(raw);
      expect(demo.people, hasLength(1));
      expect(demo.people.first.person, DemoPersonKind.buyer);
    });
  });

  group('Categories and Items parsing', () {
    test('parses Categories and skips unknown detail kind', () {
      final raw = sampleCategoriesMap();
      final list = raw['categories']! as List<Object?>;
      final first = list.first! as Map<String, Object?>;
      final details = first['details']! as List<Object?>;
      details.add(<String, Object?>{
        'key': 'future',
        'names': <String, Object?>{'en': 'Future', 'ar': 'مستقبل'},
        'kind': 'color_swatch',
      });

      final parsed = Categories.fromJson(raw);
      expect(parsed.categories, hasLength(2));
      expect(parsed.categories.first.details, hasLength(2));
    });

    test('parses Item strictly and accepts extra unknown fields', () {
      final raw = sampleItemMap()
        ..['saved'] = true
        ..['futureBadge'] = 'yes';
      final item = Item.fromJson(raw);
      expect(item.id, '33333333-3333-3333-3333-333333333331');
      expect(item.price, 4000);
      expect(item.saved, isTrue);
      expect(item.condition, ItemCondition.good);
      expect(item.photos, hasLength(2));
      expect(item.owners, hasLength(2));
    });

    test('rejects wrong types in Item and ItemCard including saved', () {
      final badSavedInt = sampleItemMap()..['saved'] = 1;
      expect(() => Item.fromJson(badSavedInt), throwsFormatException);

      final badSavedString = sampleItemMap()..['saved'] = 'true';
      expect(() => Item.fromJson(badSavedString), throwsFormatException);

      final badPrice = sampleItemMap()..['price'] = '4000';
      expect(() => Item.fromJson(badPrice), throwsFormatException);

      final badDetails = sampleItemMap()
        ..['details'] = <String, Object?>{'year': 1998};
      expect(() => Item.fromJson(badDetails), throwsFormatException);

      final missingTitle = sampleItemCardMap()..remove('title');
      expect(() => ItemCard.fromJson(missingTitle), throwsFormatException);
    });

    test('ItemCards skips unknown enum row but rejects wrong type row', () {
      final withUnknownEnum = <String, Object?>{
        'items': <Object?>[
          sampleItemCardMap(id: 'a', title: 'Kettle'),
          sampleItemCardMap(id: 'b', title: 'Future', condition: 'mint_plus'),
        ],
        'similar': true,
      };
      final parsed = ItemCards.fromJson(withUnknownEnum);
      expect(parsed.items, hasLength(1));
      expect(parsed.items.first.id, 'a');
      expect(parsed.similar, isTrue);

      final withBadType = <String, Object?>{
        'items': <Object?>[sampleItemCardMap()..['price'] = 12.5],
      };
      expect(() => ItemCards.fromJson(withBadType), throwsFormatException);
    });
  });

  group('Deals, Talks, News, and Trust parsing', () {
    test('parses Offer and Order with computed properties', () {
      final offer = Offer.fromJson(offerJson(side: 'buying'));
      expect(offer.amount, 3000);
      expect(offer.state, OfferState.open);
      expect(offer.mine, isTrue);
      expect(offer.maker.name, 'Omar');

      final order = Order.fromJson(orderJson(state: 'sent', postage: 0));
      expect(order.handedOver, isTrue);
      expect(order.stepsDone, 3);
      expect(order.buying, isTrue);
      expect(order.other.name, 'Nadia');
      expect(order.events, hasLength(2));

      final badOrder = orderJson()..['state'] = 'teleporting';
      expect(
        () => Order.fromJson(badOrder),
        throwsA(isA<UnknownEnumException>()),
      );
      final badAmount = offerJson()..['amount'] = '3000';
      expect(() => Offer.fromJson(badAmount), throwsFormatException);
    });

    test('Talk and Message ignore unknown OfferState but reject bad types', () {
      final futureOffer = offerJson(state: 'paused');
      final talk = Talk.fromJson(<String, Object?>{
        ...talkJson(withOrder: true),
        'offer': futureOffer,
      });
      expect(talk.id, talkId);
      expect(talk.offer, isNull);
      expect(talk.other.name, 'Omar');

      final message = Message.fromJson(messageJson(3, offer: futureOffer));
      expect(message.kind, MessageKind.offer);
      expect(message.offer, isNull);

      final brokenOfferTalk = <String, Object?>{
        ...talkJson(),
        'offer': <String, Object?>{...offerJson(), 'amount': 'wrong'},
      };
      expect(() => Talk.fromJson(brokenOfferTalk), throwsFormatException);
    });

    test('parses News, Wallet, Trust, Trouble, Review, and ReviewList', () {
      final news = News.fromJson(<String, Object?>{
        'id': messageId(9),
        'kind': 'price_down',
        'at': '2026-01-20T10:00:00Z',
        'seen': false,
        'item': itemShort(),
        'amount': 3500,
      });
      expect(news.kind, NewsKind.priceDown);
      expect(news.amount, 3500);

      final badNews = <String, Object?>{
        'id': messageId(9),
        'kind': 'future_news',
        'at': '2026-01-20T10:00:00Z',
        'seen': false,
        'item': itemShort(),
      };
      expect(
        () => News.fromJson(badNews),
        throwsA(isA<UnknownEnumException>()),
      );

      final wallet = Wallet.fromJson(<String, Object?>{
        'free': 5000,
        'held': 1200,
        'lines': <Object?>[
          <String, Object?>{
            'at': '2026-01-20T10:00:00Z',
            'kind': 'settle',
            'amount': 5000,
            'orderId': orderId,
          },
        ],
      });
      expect(wallet.free, 5000);
      expect(wallet.lines.single.orderId, orderId);

      final trust = Trust.fromJson(
        trustJson(
          trouble: troubleJson(state: 'decided', decision: 'part'),
          mine: reviewJson(stars: 5),
          theirs: reviewJson(stars: 4),
          canReview: false,
        ),
      );
      expect(trust.trouble?.decision, 'part');
      expect(trust.trouble?.refund, 1000);
      expect(trust.mine?.stars, 5);
      expect(trust.theirs?.afterBuying, isTrue);

      final reviews = ReviewList.fromJson(<String, Object?>{
        'count': 1,
        'average': 45,
        'reviews': <Object?>[reviewJson()],
        'next': 'c2',
      });
      expect(reviews.average, 45);
      expect(reviews.rows, hasLength(1));
      expect(reviews.next, 'c2');

      final badTrouble = troubleJson()..['at'] = 'not-a-date';
      expect(() => Trouble.fromJson(badTrouble), throwsFormatException);
      final badReview = reviewJson()..['stars'] = 'five';
      expect(() => Review.fromJson(badReview), throwsFormatException);
    });
  });
}
