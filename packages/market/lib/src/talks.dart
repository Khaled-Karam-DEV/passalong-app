import 'call.dart';
import 'problem.dart';
import 'store.dart';
import 'text.dart';
import 'views.dart';

/// Talks between a buyer and a seller about one thing. Deals write their own
/// lines into them, and news for the other side.
class Talks {
  Talks(this._store);

  final Store _store;

  static final _manyBreaks = RegExp(r'\n{10,}');

  Talk of(String id, Member member) {
    final talk = _store.find(_store.talks, id);
    if (!talk.isParty(member)) {
      throw Problem('not_found');
    }
    return talk;
  }

  Talk? _between(Item item, Member buyer) => _store.talks.values
      .where((talk) => talk.item == item && talk.buyer == buyer)
      .firstOrNull;

  Talk open(Member member, String itemId) {
    member.requireNoStaff();
    final item = _store.find(_store.items, itemId);
    final there = _between(item, member);
    if (there != null) {
      return there;
    }
    if (item.seller == member) {
      throw Problem('own_item');
    }
    if (!item.isPublic) {
      throw Problem('not_found');
    }
    _store.limit(
      _store.talks.values
          .where((talk) => talk.buyer == member)
          .map((talk) => talk.createdAt),
      50,
      const Duration(days: 1),
    );
    return _make(item, member);
  }

  Talk _make(Item item, Member buyer) {
    final talk = Talk(
      _store.ids.next(),
      item,
      buyer,
      _store.now,
      _store.nextOrder(),
    );
    return _store.talks[talk.id] = talk;
  }

  Message say(Member member, Talk talk, Call call) {
    final clientId = call.text('clientId');
    if (clientId == null || clientId.isEmpty) {
      throw Problem.field('clientId', 'missing');
    }
    final body = cleanLines(
      call.text('body') ?? '',
    ).replaceAll(_manyBreaks, '\n\n');
    if (body.isEmpty) {
      throw Problem.field('body', 'missing');
    }
    if (body.length > _store.rules.messageMax) {
      throw Problem.field('body', 'too_long');
    }
    final other = member == talk.buyer ? talk.seller : talk.buyer;
    if (other.closed) {
      throw Problem('not_found');
    }
    // The same message can arrive twice. It is one message.
    for (final message in talk.messages) {
      if (message.clientId == clientId) {
        if (message.sender != member) {
          throw Problem.field('clientId', 'taken');
        }
        return message;
      }
    }
    _store.limit(
      _store.talks.values
          .where((one) => one.isParty(member))
          .expand((one) => one.messages)
          .where((one) => one.kind == 'text' && one.sender == member)
          .map((one) => one.at),
      60,
      const Duration(minutes: 1),
    );
    final message = Message(
      _store.ids.next(),
      talk,
      member,
      'text',
      _store.now,
      body: body,
      clientId: clientId,
    );
    _add(message);
    _tellBoth(talk, {
      'kind': 'message',
      'talkId': talk.id,
      'messageId': message.id,
      'itemId': talk.item.id,
    });
    return message;
  }

  void _add(Message message) {
    message.talk
      ..messages.add(message)
      ..lastAt = message.at;
  }

  void _tellBoth(Talk talk, Json event) {
    _store.tell?.call(talk.buyer, event);
    _store.tell?.call(talk.seller, event);
  }

  void see(Member member, Talk talk, Call call) {
    final id = call.text('messageId');
    final at = talk.messages.indexWhere((message) => message.id == id);
    if (at < 0) {
      throw Problem.field('messageId', 'unknown');
    }
    if (at + 1 > (talk.seen[member] ?? 0)) {
      talk.seen[member] = at + 1;
      _store.tell?.call(member, {'kind': 'news', 'talkId': talk.id});
    }
  }

  /// Something happened in a deal. [actor] is null when it was the clock.
  void happened(
    String kind, {
    required Item item,
    required Member buyer,
    required Member? actor,
    Offer? offer,
    Order? order,
    int? amount,
  }) {
    final talk = _between(item, buyer) ?? _make(item, buyer);
    final isOffer = kind.startsWith('offer_');
    Message? line;
    if (kind == 'offer_made' || kind == 'offer_countered') {
      // An offer keeps its one line, and the line shows how it stands now.
      line = Message(
        _store.ids.next(),
        talk,
        actor,
        'offer',
        _store.now,
        offer: offer,
      );
    } else if (kind.startsWith('order_')) {
      line = Message(
        _store.ids.next(),
        talk,
        actor,
        'order',
        _store.now,
        order: order,
        event: kind.substring('order_'.length),
      );
    }
    if (line != null) {
      _add(line);
    }
    _tellBoth(talk, {
      'kind': isOffer ? 'offer' : 'order',
      'talkId': talk.id,
      'messageId': ?line?.id,
      'offerId': ?offer?.id,
      'orderId': ?order?.id,
      'itemId': item.id,
    });
    // An accepted offer begins an order. One piece of news is enough for both.
    final toldByOffer = kind == 'order_began' && offer != null;
    if (kind == 'offer_withdrawn' || kind == 'offer_expired' || toldByOffer) {
      return;
    }
    for (final reader in [buyer, item.seller]) {
      if (reader == actor) {
        continue;
      }
      _store.news.add(
        News(
          _store.ids.next(),
          reader,
          kind == 'order_settled_problem' ? 'order_done' : kind,
          _store.now,
          item,
          person: reader == buyer ? item.seller : buyer,
          amount: amount,
          talk: talk,
          order: order,
        ),
      );
    }
  }

  // Answers

  Json talkView(Talk talk, Member reader) {
    final offer = _store.offers.values
        .where((one) => one.item == talk.item && one.buyer == talk.buyer)
        .where((one) => one.isOpenAt(_store.now))
        .lastOrNull;
    final order = _store.orders.values
        .where((one) => one.item == talk.item && one.buyer == talk.buyer)
        .lastOrNull;
    return {
      'id': talk.id,
      'item': itemShort(talk.item),
      'buyer': personView(talk.buyer),
      'seller': personView(talk.seller),
      'side': reader == talk.buyer ? 'buying' : 'selling',
      'lastAt': time(talk.lastAt),
      if (talk.messages.isNotEmpty)
        'last': messageView(talk.messages.last, reader),
      'unread': talk.unreadFor(reader),
      if (offer != null) 'offer': offerView(offer, reader, _store.now),
      'orderId': ?order?.id,
    };
  }

  Json messageView(Message message, Member reader) {
    final mine = message.sender == reader;
    return {
      'id': message.id,
      'talkId': message.talk.id,
      'kind': message.kind,
      'at': time(message.at),
      'mine': mine,
      if (mine) 'clientId': ?message.clientId,
      'body': ?message.body,
      if (message.offer case final Offer offer)
        'offer': offerView(offer, reader, _store.now),
      if (message.order case final Order order)
        'order': {'id': order.id, 'kind': message.event},
    };
  }

  Json list(Member member, String? cursor) {
    final page = pageOf(
      _store.talks.values.where((talk) => talk.isParty(member)),
      (talk) => (talk.lastAt.millisecondsSinceEpoch, talk.order),
      cursor,
    );
    return {
      'talks': [for (final talk in page.rows) talkView(talk, member)],
      'next': ?page.next,
    };
  }

  Json messages(Member member, Talk talk, String? cursor) {
    final page = pageOf(talk.messages.indexed, (row) => (row.$1, 0), cursor);
    return {
      'messages': [for (final (_, one) in page.rows) messageView(one, member)],
      'next': ?page.next,
    };
  }

  Json counts(Member member) => {
    'talks': _store.talks.values
        .where((talk) => talk.isParty(member) && talk.unreadFor(member) > 0)
        .length,
    'news': _store.news
        .where((one) => one.reader == member && !one.seen)
        .length,
  };

  Json news(Member member, String? cursor) {
    final page = pageOf(
      _store.news.indexed.where((row) => row.$2.reader == member),
      (row) => (row.$1, 0),
      cursor,
    );
    return {
      'news': [
        for (final (_, one) in page.rows)
          {
            'id': one.id,
            'kind': one.kind,
            'at': time(one.at),
            'seen': one.seen,
            'item': itemShort(one.item),
            if (one.person case final Member person)
              'person': personView(person),
            'amount': ?one.amount,
            'talkId': ?one.talk?.id,
            'orderId': ?one.order?.id,
          },
      ],
      'next': ?page.next,
    };
  }

  void seeNews(Member member) {
    for (final one in _store.news) {
      if (one.reader == member) {
        one.seen = true;
      }
    }
    _store.tell?.call(member, {'kind': 'news'});
  }
}
