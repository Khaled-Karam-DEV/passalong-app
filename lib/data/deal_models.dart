import 'item_models.dart';
import 'json_parse.dart';
import 'people_models.dart';

T _byWire<T extends Enum>(List<T> all, String Function(T) wire, String value) {
  for (final one in all) {
    if (wire(one) == value) {
      return one;
    }
  }
  throw UnknownEnumException(value);
}

/// What the reader may do now. A newer server may allow more than we know.
Set<String> _readCan(Map<String, Object?> json) =>
    asJsonList(json['can'], 'can').whereType<String>().toSet();

enum DealSide {
  buying('buying'),
  selling('selling');

  const DealSide(this.wire);

  final String wire;

  static DealSide parse(String value) =>
      _byWire(values, (DealSide s) => s.wire, value);
}

class ItemShort {
  const ItemShort({
    required this.id,
    required this.title,
    required this.state,
    this.price,
  });

  factory ItemShort.fromJson(Object? json) {
    final map = asJsonMap(json, 'ItemShort');
    return ItemShort(
      id: readString(map, 'id'),
      title: readString(map, 'title'),
      price: readOptionalInt(map, 'price'),
      state: ItemState.parse(readString(map, 'state')),
    );
  }

  final String id;
  final String title;
  final int? price;
  final ItemState state;
}

enum OfferState {
  open('open'),
  accepted('accepted'),
  declined('declined'),
  withdrawn('withdrawn'),
  countered('countered'),
  expired('expired'),
  lapsed('lapsed');

  const OfferState(this.wire);

  final String wire;

  static OfferState parse(String value) =>
      _byWire(values, (OfferState s) => s.wire, value);
}

class Offer {
  const Offer({
    required this.id,
    required this.item,
    required this.buyer,
    required this.seller,
    required this.madeByBuyer,
    required this.side,
    required this.amount,
    required this.state,
    required this.expiresAt,
    required this.can,
    this.orderId,
  });

  factory Offer.fromJson(Object? json) {
    final map = asJsonMap(json, 'Offer');
    return Offer(
      id: readString(map, 'id'),
      item: ItemShort.fromJson(map['item']),
      buyer: Person.fromJson(map['buyer']),
      seller: Person.fromJson(map['seller']),
      madeByBuyer: readString(map, 'madeBy') == 'buyer',
      side: DealSide.parse(readString(map, 'side')),
      amount: readInt(map, 'amount'),
      state: OfferState.parse(readString(map, 'state')),
      expiresAt: readDateTime(map, 'expiresAt'),
      orderId: readOptionalString(map, 'orderId'),
      can: _readCan(map),
    );
  }

  final String id;
  final ItemShort item;
  final Person buyer;
  final Person seller;
  final bool madeByBuyer;
  final DealSide side;
  final int amount;
  final OfferState state;
  final DateTime expiresAt;
  final String? orderId;
  final Set<String> can;

  Person get maker => madeByBuyer ? buyer : seller;
  bool get mine => madeByBuyer == (side == DealSide.buying);
}

class Address {
  const Address({
    required this.name,
    required this.street,
    required this.town,
    required this.country,
    this.postcode = '',
  });

  factory Address.fromJson(Object? json) {
    final map = asJsonMap(json, 'Address');
    return Address(
      name: readString(map, 'name'),
      street: readString(map, 'street'),
      town: readString(map, 'town'),
      postcode: readOptionalString(map, 'postcode') ?? '',
      country: readString(map, 'country'),
    );
  }

  final String name;
  final String street;
  final String town;
  final String postcode;
  final String country;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'street': street,
    'town': town,
    if (postcode.isNotEmpty) 'postcode': postcode,
    'country': country,
  };
}

enum OrderState {
  toPay('to_pay'),
  held('held'),
  sent('sent'),
  problem('problem'),
  done('done'),
  cancelled('cancelled'),
  refunded('refunded');

  const OrderState(this.wire);

  final String wire;

  static OrderState parse(String value) =>
      _byWire(values, (OrderState s) => s.wire, value);
}

class OrderEvent {
  const OrderEvent({required this.at, required this.kind, this.note = ''});

  factory OrderEvent.fromJson(Object? json) {
    final map = asJsonMap(json, 'OrderEvent');
    return OrderEvent(
      at: readDateTime(map, 'at'),
      kind: readString(map, 'kind'),
      note: readOptionalString(map, 'note') ?? '',
    );
  }

  final DateTime at;
  final String kind;
  final String note;
}

class Order {
  const Order({
    required this.id,
    required this.item,
    required this.buyer,
    required this.seller,
    required this.side,
    required this.state,
    required this.price,
    required this.postage,
    required this.fee,
    required this.total,
    required this.refunded,
    required this.version,
    required this.payBy,
    required this.events,
    required this.can,
    this.address,
    this.tracking = '',
    this.paidAt,
    this.sendBy,
    this.sentAt,
    this.settleBy,
  });

  factory Order.fromJson(Object? json) {
    final map = asJsonMap(json, 'Order');
    return Order(
      id: readString(map, 'id'),
      item: ItemShort.fromJson(map['item']),
      buyer: Person.fromJson(map['buyer']),
      seller: Person.fromJson(map['seller']),
      side: DealSide.parse(readString(map, 'side')),
      state: OrderState.parse(readString(map, 'state')),
      price: readInt(map, 'price'),
      postage: readInt(map, 'postage'),
      fee: readInt(map, 'fee'),
      total: readInt(map, 'total'),
      refunded: readInt(map, 'refunded'),
      version: readInt(map, 'version'),
      payBy: readDateTime(map, 'payBy'),
      address: map['address'] == null ? null : Address.fromJson(map['address']),
      tracking: readOptionalString(map, 'tracking') ?? '',
      paidAt: readOptionalDateTime(map, 'paidAt'),
      sendBy: readOptionalDateTime(map, 'sendBy'),
      sentAt: readOptionalDateTime(map, 'sentAt'),
      settleBy: readOptionalDateTime(map, 'settleBy'),
      events: readLenientList(map, 'events', OrderEvent.fromJson),
      can: _readCan(map),
    );
  }

  final String id;
  final ItemShort item;
  final Person buyer;
  final Person seller;
  final DealSide side;
  final OrderState state;
  final int price;
  final int postage;
  final int fee;
  final int total;
  final int refunded;
  final int version;
  final DateTime payBy;
  final Address? address;
  final String tracking;
  final DateTime? paidAt;
  final DateTime? sendBy;
  final DateTime? sentAt;
  final DateTime? settleBy;
  final List<OrderEvent> events;
  final Set<String> can;

  bool get buying => side == DealSide.buying;
  Person get other => buying ? seller : buyer;

  /// Without postage the two meet, and no address is asked for.
  bool get handedOver => postage == 0;

  bool get isOver =>
      state == OrderState.done ||
      state == OrderState.cancelled ||
      state == OrderState.refunded;

  /// How many of the four steps are behind us: reserved, paid, sent, right.
  int get stepsDone {
    if (state == OrderState.done) {
      return 4;
    }
    if (sentAt != null) {
      return 3;
    }
    return paidAt != null ? 2 : 1;
  }
}

class WalletLine {
  const WalletLine({
    required this.at,
    required this.kind,
    required this.amount,
    this.orderId,
  });

  factory WalletLine.fromJson(Object? json) {
    final map = asJsonMap(json, 'WalletLine');
    return WalletLine(
      at: readDateTime(map, 'at'),
      kind: readString(map, 'kind'),
      amount: readInt(map, 'amount'),
      orderId: readOptionalString(map, 'orderId'),
    );
  }

  final DateTime at;
  final String kind;
  final int amount;
  final String? orderId;
}

class Wallet {
  const Wallet({required this.free, required this.held, required this.lines});

  factory Wallet.fromJson(Object? json) {
    final map = asJsonMap(json, 'Wallet');
    return Wallet(
      free: readInt(map, 'free'),
      held: readInt(map, 'held'),
      lines: readLenientList(map, 'lines', WalletLine.fromJson),
    );
  }

  final int free;
  final int held;
  final List<WalletLine> lines;
}

/// One page of a list that goes on behind [next].
class RowPage<T> {
  const RowPage({required this.rows, this.next});

  factory RowPage.fromJson(
    Object? json,
    String key,
    T Function(Object? row) parse,
  ) {
    final map = asJsonMap(json, key);
    return RowPage<T>(
      rows: readLenientList<T>(map, key, parse),
      next: readOptionalString(map, 'next'),
    );
  }

  final List<T> rows;
  final String? next;
}
