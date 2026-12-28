import 'data.dart';
import 'ids.dart';
import 'ledger.dart';
import 'problem.dart';
import 'rules.dart';

class Member {
  Member(
    this.id,
    this.email,
    this.name,
    this.town,
    this.language,
    this.role,
    this.password,
    this.since,
  );

  final String id;
  String email;
  String name;
  String town;
  String language;
  final String role;
  final DateTime since;

  /// Sealed. Null for the people of the demo, who have none.
  String? password;
  bool closed = false;

  bool get isStaff => role == 'staff';

  void requireNoStaff() {
    if (isStaff) {
      throw Problem('not_allowed');
    }
  }
}

class Photo {
  const Photo(this.id, this.width, this.height, this.picture);

  final String id;
  final int width;
  final int height;

  /// The bytes, or the name of a picture that comes with the app.
  final Object picture;

  Map<String, Object?> toJson() => {'id': id, 'width': width, 'height': height};
}

class Item {
  Item(this.id, this.seller, this.createdAt, this.order);

  final String id;
  final Member seller;
  DateTime createdAt;

  /// The place in the order of making. It decides between two equal times.
  final int order;
  String title = '';
  String description = '';
  String? category;
  String? condition;
  Map<String, String> details = const {};
  int? price;
  int postage = 0;
  String state = 'draft';
  int version = 0;
  DateTime? publishedAt;
  Item? passedFrom;
  final List<Photo> photos = [];

  bool get isPublic =>
      state == 'live' || state == 'reserved' || state == 'sold';
  bool canBeSeenBy(Member? reader) =>
      isPublic ||
      (state != 'removed' &&
          reader != null &&
          (reader == seller || reader.isStaff));

  /// The account of the seller is closed. Its things go, also the sold ones.
  void goAway() {
    state = 'removed';
    version++;
  }

  void become(String next) {
    const ways = {
      'draft': {'live', 'removed', 'hidden'},
      'live': {'draft', 'removed', 'reserved', 'hidden'},
      'reserved': {'live', 'sold', 'draft'},
      'hidden': {'draft'},
      'sold': {'draft'},
    };
    if (!(ways[state]?.contains(next) ?? false)) {
      throw StateError('An item cannot go from $state to $next');
    }
    state = next;
    version++;
  }
}

class Offer {
  Offer(
    this.id,
    this.item,
    this.buyer,
    this.maker,
    this.amount,
    this.createdAt,
    this.expiresAt,
  );

  final String id;
  final Item item;
  final Member buyer;
  final Member maker;
  final int amount;
  final DateTime createdAt;
  final DateTime expiresAt;
  String state = 'open';
  String? orderId;

  bool isOpenAt(DateTime now) => state == 'open' && now.isBefore(expiresAt);
}

class OrderEvent {
  const OrderEvent(this.id, this.at, this.actor, this.kind, this.note);

  final String id;
  final DateTime at;
  final String actor;
  final String kind;
  final String note;
}

class Order {
  Order(
    this.id,
    this.item,
    this.buyer,
    this.price,
    this.fee,
    this.createdAt,
    this.payBy,
    this.offer,
  ) : postage = item.postage;

  final String id;
  final Item item;
  final Member buyer;
  final int price;
  final int postage;
  final int fee;
  final DateTime createdAt;
  final DateTime payBy;
  final Offer? offer;
  String state = 'to_pay';
  int refunded = 0;
  int version = 0;
  Map<String, Object?>? address;
  String? tracking;
  DateTime? paidAt;
  DateTime? sendBy;
  DateTime? sentAt;
  DateTime? settleBy;
  DateTime? closedAt;
  final List<OrderEvent> events = [];

  Member get seller => item.seller;
  int get total => price + postage + fee;
  bool get isOpen =>
      const {'to_pay', 'held', 'sent', 'problem'}.contains(state);
  bool isParty(Member member) => member == buyer || member == seller;

  /// When the clock has something to do with it.
  DateTime? get due => switch (state) {
    'to_pay' => payBy,
    'held' => sendBy,
    'sent' => settleBy,
    _ => null,
  };
}

class Message {
  const Message(
    this.id,
    this.talk,
    this.sender,
    this.kind,
    this.at, {
    this.body,
    this.clientId,
    this.offer,
    this.order,
    this.event,
  });

  final String id;
  final Talk talk;
  final Member? sender;
  final String kind;
  final DateTime at;
  final String? body;
  final String? clientId;
  final Offer? offer;
  final Order? order;
  final String? event;
}

class Talk {
  Talk(this.id, this.item, this.buyer, this.createdAt, this.order)
    : lastAt = createdAt;

  final String id;
  final Item item;
  final Member buyer;
  final DateTime createdAt;
  final int order;
  DateTime lastAt;
  final List<Message> messages = [];

  /// How many messages each side has seen.
  final Map<Member, int> seen = {};

  Member get seller => item.seller;
  bool isParty(Member member) => member == buyer || member == seller;
  int unreadFor(Member reader) => messages
      .skip(seen[reader] ?? 0)
      .where((message) => message.sender != reader)
      .length;
}

class News {
  News(
    this.id,
    this.reader,
    this.kind,
    this.at,
    this.item, {
    this.person,
    this.amount,
    this.talk,
    this.order,
  });

  final String id;
  final Member reader;
  final String kind;
  final DateTime at;
  final Item item;
  final Member? person;
  final int? amount;
  final Talk? talk;
  final Order? order;
  bool seen = false;
}

class Trouble {
  Trouble(this.order, this.reason, this.words, this.at);

  final Order order;
  final String reason;
  final String words;
  final DateTime at;
  final List<Photo> photos = [];
  String state = 'open';
  String? decision;
  int? refund;
  String? note;
  DateTime? closedAt;
}

class Review {
  Review(
    this.order,
    this.writer,
    this.stars,
    this.words,
    this.at,
    this.shownAt,
  );

  final Order order;
  final Member writer;
  final int stars;
  final String words;
  final DateTime at;

  /// Nobody reads it before both have written, or before the time is over.
  DateTime shownAt;

  Member get about => writer == order.buyer ? order.seller : order.buyer;
}

class Saved {
  Saved(this.member, this.item, this.toldPrice, this.at, this.order);

  final Member member;
  final Item item;
  int toldPrice;
  final DateTime at;
  final int order;
}

typedef Report = ({
  Item item,
  Member by,
  String reason,
  String words,
  DateTime at,
});

/// Everything the shop knows, and the time it is there.
class Store {
  Store(this.data, String seed, this.now) : ids = Ids(seed);

  final DemoData data;
  final Rules rules = const Rules();
  final Ids ids;
  final Ledger ledger = Ledger();
  DateTime now;

  final Map<String, Member> members = {};
  final Map<String, Member> demoPeople = {};
  final Map<String, Member> sessions = {};
  final Map<String, Item> items = {};
  final Map<String, Offer> offers = {};
  final Map<String, Order> orders = {};
  final Map<String, Talk> talks = {};
  final Map<String, Trouble> troubles = {};
  final Map<String, Photo> photos = {};
  final List<News> news = [];
  final List<Review> reviews = [];
  final List<Saved> saved = [];
  final List<Report> reports = [];

  /// The live line: what to tell whom, as soon as it has happened.
  void Function(Member member, Map<String, Object?> event)? tell;

  int _order = 0;
  int nextOrder() => _order++;

  T find<T>(Map<String, T> all, String id) =>
      all[id] ?? (throw Problem('not_found'));

  /// How many of [times] lie in the last [window]. Too many is refused.
  void limit(Iterable<DateTime> times, int most, Duration window) {
    final recent = times.where((at) => at.isAfter(now.subtract(window)));
    if (recent.length >= most) {
      final oldest = recent.reduce((a, b) => a.isBefore(b) ? a : b);
      final wait = oldest.add(window).difference(now).inMilliseconds;
      throw Problem.tooMany((wait + 999) ~/ 1000);
    }
  }
}
