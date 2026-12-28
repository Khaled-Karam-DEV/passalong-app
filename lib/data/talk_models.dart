import 'deal_models.dart';
import 'json_parse.dart';
import 'people_models.dart';

enum MessageKind {
  text('text'),
  offer('offer'),
  order('order');

  const MessageKind(this.wire);

  final String wire;

  static MessageKind parse(String value) {
    return switch (value) {
      'text' => MessageKind.text,
      'offer' => MessageKind.offer,
      'order' => MessageKind.order,
      _ => throw UnknownEnumException(value),
    };
  }
}

class Message {
  const Message({
    required this.id,
    required this.kind,
    required this.at,
    required this.mine,
    this.clientId,
    this.body = '',
    this.offer,
    this.orderId,
    this.orderKind,
  });

  factory Message.fromJson(Object? json) {
    final map = asJsonMap(json, 'Message');
    final order = map['order'] == null
        ? null
        : asJsonMap(map['order'], 'order');
    return Message(
      id: readString(map, 'id'),
      kind: MessageKind.parse(readString(map, 'kind')),
      at: readDateTime(map, 'at'),
      mine: readBool(map, 'mine'),
      clientId: readOptionalString(map, 'clientId'),
      body: readOptionalString(map, 'body') ?? '',
      offer: _readOffer(map['offer']),
      orderId: order == null ? null : readString(order, 'id'),
      orderKind: order == null ? null : readString(order, 'kind'),
    );
  }

  final String id;
  final MessageKind kind;
  final DateTime at;
  final bool mine;
  final String? clientId;
  final String body;
  final Offer? offer;
  final String? orderId;
  final String? orderKind;

  Message withOffer(Offer fresh) => Message(
    id: id,
    kind: kind,
    at: at,
    mine: mine,
    clientId: clientId,
    body: body,
    offer: fresh,
    orderId: orderId,
    orderKind: orderKind,
  );
}

class Talk {
  const Talk({
    required this.id,
    required this.item,
    required this.buyer,
    required this.seller,
    required this.side,
    required this.lastAt,
    required this.unread,
    this.last,
    this.offer,
    this.orderId,
  });

  factory Talk.fromJson(Object? json) {
    final map = asJsonMap(json, 'Talk');
    Message? last;
    try {
      last = map['last'] == null ? null : Message.fromJson(map['last']);
    } on UnknownEnumException {
      // A newer kind of message. The talk itself can still be opened.
    }
    return Talk(
      id: readString(map, 'id'),
      item: ItemShort.fromJson(map['item']),
      buyer: Person.fromJson(map['buyer']),
      seller: Person.fromJson(map['seller']),
      side: DealSide.parse(readString(map, 'side')),
      lastAt: readDateTime(map, 'lastAt'),
      last: last,
      unread: readInt(map, 'unread'),
      offer: _readOffer(map['offer']),
      orderId: readOptionalString(map, 'orderId'),
    );
  }

  final String id;
  final ItemShort item;
  final Person buyer;
  final Person seller;
  final DealSide side;
  final DateTime lastAt;
  final Message? last;
  final int unread;
  final Offer? offer;
  final String? orderId;

  Person get other => side == DealSide.buying ? seller : buyer;
}

enum NewsKind {
  offerMade('offer_made'),
  offerAccepted('offer_accepted'),
  offerDeclined('offer_declined'),
  offerCountered('offer_countered'),
  orderBegan('order_began'),
  orderPaid('order_paid'),
  orderSent('order_sent'),
  orderDone('order_done'),
  orderCancelled('order_cancelled'),
  orderProblem('order_problem'),
  orderRefunded('order_refunded'),
  reviewWritten('review_written'),
  itemHidden('item_hidden'),
  priceDown('price_down');

  const NewsKind(this.wire);

  final String wire;

  static NewsKind parse(String value) {
    for (final kind in values) {
      if (kind.wire == value) {
        return kind;
      }
    }
    throw UnknownEnumException(value);
  }
}

class News {
  const News({
    required this.id,
    required this.kind,
    required this.at,
    required this.seen,
    required this.item,
    this.person,
    this.amount,
    this.talkId,
    this.orderId,
  });

  factory News.fromJson(Object? json) {
    final map = asJsonMap(json, 'News');
    return News(
      id: readString(map, 'id'),
      kind: NewsKind.parse(readString(map, 'kind')),
      at: readDateTime(map, 'at'),
      seen: readBool(map, 'seen'),
      item: ItemShort.fromJson(map['item']),
      person: map['person'] == null ? null : Person.fromJson(map['person']),
      amount: readOptionalInt(map, 'amount'),
      talkId: readOptionalString(map, 'talkId'),
      orderId: readOptionalString(map, 'orderId'),
    );
  }

  final String id;
  final NewsKind kind;
  final DateTime at;
  final bool seen;
  final ItemShort item;
  final Person? person;
  final int? amount;
  final String? talkId;
  final String? orderId;
}

Offer? _readOffer(Object? raw) {
  if (raw == null) {
    return null;
  }
  try {
    return Offer.fromJson(raw);
  } on UnknownEnumException {
    return null;
  }
}
