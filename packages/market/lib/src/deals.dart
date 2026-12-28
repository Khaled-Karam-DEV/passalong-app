import 'call.dart';
import 'ledger.dart';
import 'problem.dart';
import 'store.dart';
import 'talks.dart';
import 'text.dart';
import 'views.dart';

/// Offers and orders. Every step of an order says who may do it and what
/// happens to the money and to the item.
class Deals {
  Deals(this._store, this._talks);

  final Store _store;
  final Talks _talks;

  Ledger get _ledger => _store.ledger;

  // Offers

  Offer offerOf(String id, Member member) {
    final offer = _store.find(_store.offers, id);
    if (member != offer.buyer && member != offer.item.seller) {
      throw Problem('not_found');
    }
    return offer;
  }

  Offer makeOffer(Member buyer, String itemId, int amount) {
    buyer.requireNoStaff();
    final item = _forSale(buyer, itemId);
    _checkAmount(amount, item.price!);
    _checkPace(buyer);
    if (openOffer(item, buyer) != null) {
      throw Problem('wrong_state');
    }
    final offer = _addOffer(item, buyer, buyer, amount);
    _tellOffer('offer_made', offer, buyer);
    return offer;
  }

  Offer counter(Member member, Offer offer, int amount) {
    _mayAnswer(member, offer);
    _checkAmount(amount, offer.item.price!);
    _checkPace(member);
    offer.state = 'countered';
    final next = _addOffer(offer.item, offer.buyer, member, amount);
    _tellOffer('offer_countered', next, member);
    return next;
  }

  void decline(Member member, Offer offer) {
    _mayAnswer(member, offer);
    offer.state = 'declined';
    _tellOffer('offer_declined', offer, member);
  }

  void withdraw(Member member, Offer offer) {
    if (!offer.isOpenAt(_store.now) || offer.maker != member) {
      throw Problem('wrong_state');
    }
    offer.state = 'withdrawn';
    _tellOffer('offer_withdrawn', offer, member);
  }

  Order accept(Member member, Offer offer) {
    _mayAnswer(member, offer);
    offer.state = 'accepted';
    final order = _begin(offer.item, offer.buyer, offer.amount, member, offer);
    offer.orderId = order.id;
    _tellOffer('offer_accepted', offer, member, order);
    return order;
  }

  Offer? openOffer(Item item, Member buyer) => _store.offers.values
      .where((offer) => offer.item == item && offer.buyer == buyer)
      .where((offer) => offer.isOpenAt(_store.now))
      .firstOrNull;

  /// Another price, or not up any more: what was offered does not count.
  void termsChanged(Item item) {
    for (final offer in _store.offers.values) {
      if (offer.item == item && offer.state == 'open') {
        offer.state = 'lapsed';
      }
    }
  }

  void _mayAnswer(Member member, Offer offer) {
    if (!offer.isOpenAt(_store.now) || offer.maker == member) {
      throw Problem('wrong_state');
    }
    if (offer.item.state != 'live') {
      throw Problem('item_gone');
    }
  }

  void _checkAmount(int amount, int price) {
    if (amount < _store.rules.lowestOffer(price)) {
      throw Problem('offer_too_low');
    }
    if (amount > price) {
      throw Problem.field('amount', 'too_large');
    }
  }

  void _checkPace(Member member) => _store.limit(
    _store.offers.values
        .where((offer) => offer.maker == member)
        .map((offer) => offer.createdAt),
    30,
    const Duration(hours: 1),
  );

  Offer _addOffer(Item item, Member buyer, Member maker, int amount) {
    final offer = Offer(
      _store.ids.next(),
      item,
      buyer,
      maker,
      amount,
      _store.now,
      _store.now.add(_store.rules.offerLives),
    );
    return _store.offers[offer.id] = offer;
  }

  void _tellOffer(String kind, Offer offer, Member? actor, [Order? order]) =>
      _talks.happened(
        kind,
        item: offer.item,
        buyer: offer.buyer,
        actor: actor,
        offer: offer,
        order: order,
        amount: offer.amount,
      );

  // Orders

  Item _forSale(Member buyer, String itemId) {
    final item = _store.find(_store.items, itemId);
    if (item.seller == buyer) {
      throw Problem('own_item');
    }
    if (!item.isPublic) {
      throw Problem('not_found');
    }
    if (item.state != 'live') {
      throw Problem('item_gone');
    }
    return item;
  }

  Order orderOf(String id, Member member) {
    final order = _store.find(_store.orders, id);
    if (!order.isParty(member)) {
      throw Problem('not_found');
    }
    return order;
  }

  Order buyNow(Member buyer, String itemId) {
    buyer.requireNoStaff();
    final item = _forSale(buyer, itemId);
    final own = _store.orders.values.where((order) => order.buyer == buyer);
    // Reserving costs nothing, so nobody may keep things by never paying.
    if (own.where((order) => order.state == 'to_pay').length >= 5) {
      throw Problem.tooMany(_store.rules.buyNowPayWindow.inSeconds);
    }
    final dayAgo = _store.now.subtract(const Duration(days: 1));
    final left = own.where(
      (order) =>
          order.item == item &&
          order.state == 'cancelled' &&
          order.paidAt == null &&
          order.createdAt.isAfter(dayAgo),
    );
    if (left.length >= 2) {
      throw Problem.tooMany(const Duration(hours: 12).inSeconds);
    }
    return _begin(item, buyer, item.price!, buyer, null);
  }

  Order _begin(Item item, Member buyer, int price, Member actor, Offer? offer) {
    item.become('reserved');
    termsChanged(item);
    final order = Order(
      _store.ids.next(),
      item,
      buyer,
      price,
      _store.rules.feeFor(price),
      _store.now,
      _store.now.add(
        offer == null
            ? _store.rules.buyNowPayWindow
            : _store.rules.offerPayWindow,
      ),
      offer,
    );
    _store.orders[order.id] = order;
    _write(order, actor, 'began', price);
    return order;
  }

  void pay(Member member, Order order, Call call) {
    if (order.state != 'to_pay' ||
        member != order.buyer ||
        !_store.now.isBefore(order.payBy)) {
      throw Problem('wrong_state');
    }
    final card = call.text('card');
    if (card != 'good' && card != 'refused') {
      throw Problem.field('card', card == null ? 'missing' : 'unknown');
    }
    // Without postage it is handed over in person. What nobody needs is not kept.
    final handedOver = order.postage == 0;
    final address = handedOver ? null : _readAddress(call.fields['address']);
    final refusals = order.events.where((one) => one.kind == 'card_refused');
    if (refusals.length >= 10) {
      throw Problem.tooMany(_store.rules.buyNowPayWindow.inSeconds);
    }
    if (card == 'refused') {
      _event(order, member, 'card_refused');
      throw Problem('card_refused', kept: true);
    }
    _ledger.pay(order.id, order.total, _store.now);
    order
      ..state = 'held'
      ..paidAt = _store.now
      ..sendBy = _store.now.add(_store.rules.sendWindow)
      ..address = address;
    _write(order, member, 'paid', order.total);
  }

  static Json _readAddress(Object? raw) {
    if (raw == null) {
      throw Problem.field('address', 'missing');
    }
    if (raw is! Json) {
      throw Problem.field('address', 'format');
    }
    const most = {
      'name': 100,
      'street': 200,
      'town': 100,
      'postcode': 20,
      'country': 60,
    };
    final errors = <String, String>{};
    final clean = <String, Object?>{};
    for (final MapEntry(key: name, value: length) in most.entries) {
      final value = raw[name];
      if (value is! String?) {
        errors['address.$name'] = 'format';
        continue;
      }
      final text = cleanLine(value ?? '');
      if (text.length > length) {
        errors['address.$name'] = 'too_long';
      } else if (text.isNotEmpty) {
        clean[name] = text;
      } else if (name != 'postcode') {
        errors['address.$name'] = 'missing';
      }
    }
    if (errors.isNotEmpty) {
      throw Problem.invalid(errors);
    }
    return clean;
  }

  void send(Member member, Order order, Call call) {
    if (order.state != 'held' || member != order.seller) {
      throw Problem('wrong_state');
    }
    final raw = call.text('tracking');
    if (raw == null) {
      throw Problem.field('tracking', 'missing');
    }
    final tracking = cleanLine(raw);
    if (tracking.length > 200) {
      throw Problem.field('tracking', 'too_long');
    }
    order
      ..state = 'sent'
      ..tracking = tracking
      ..sentAt = _store.now
      ..settleBy = _store.now.add(_store.rules.settleWindow);
    _write(order, member, 'sent', order.price, note: tracking);
  }

  /// [member] is null when the clock does it.
  void cancel(Member? member, Order order) {
    final late = order.due != null && !_store.now.isBefore(order.due!);
    final allowed = switch (order.state) {
      'to_pay' => true,
      'held' => member != order.buyer || late,
      _ => false,
    };
    if (!allowed) {
      throw Problem('wrong_state');
    }
    final back = order.state == 'held' ? order.total : 0;
    if (back > 0) {
      _ledger.refund(order.id, back, _store.now);
    }
    order.item.become('live');
    order
      ..state = 'cancelled'
      ..refunded = back
      ..closedAt = _store.now;
    _write(order, member, 'cancelled', back > 0 ? back : order.price);
  }

  /// The buyer says that it is right, or the clock after seven days.
  void right(Member? member, Order order) {
    final fromProblem = order.state == 'problem' && member != null;
    if (order.state != 'sent' && !fromProblem ||
        member != null && member != order.buyer) {
      throw Problem('wrong_state');
    }
    _finish(order, member, 'done', refund: 0);
    final trouble = _store.troubles[order.id];
    if (trouble != null && trouble.state == 'open') {
      trouble
        ..state = 'withdrawn'
        ..closedAt = _store.now;
    }
  }

  void problem(Member member, Order order, String reason) {
    if (order.state != 'sent' || member != order.buyer) {
      throw Problem('wrong_state');
    }
    order.state = 'problem';
    _write(order, member, 'problem', order.price, note: reason);
  }

  /// The staff looks at a problem: the buyer gets everything back, or the
  /// seller is paid.
  void decide(Member staff, Order order, String decision) {
    if (!staff.isStaff) {
      throw Problem('not_allowed');
    }
    if (order.state != 'problem') {
      throw Problem('wrong_state');
    }
    if (decision == 'all') {
      _ledger.refund(order.id, order.total, _store.now);
      order.item.become('draft');
      order
        ..state = 'refunded'
        ..refunded = order.total
        ..closedAt = _store.now;
      _write(order, staff, 'refunded', order.total);
    } else {
      _finish(order, staff, 'settled_problem', refund: 0);
    }
    _store.troubles[order.id]
      ?..state = 'decided'
      ..decision = decision
      ..refund = order.refunded
      ..closedAt = _store.now;
  }

  void _finish(Order order, Member? actor, String kind, {required int refund}) {
    _ledger.settle(
      order.id,
      order.seller.id,
      _store.now,
      toSeller: order.price + order.postage - refund,
      fee: order.fee,
      refund: refund,
    );
    order.item.become('sold');
    order
      ..state = 'done'
      ..refunded = refund
      ..closedAt = _store.now;
    _write(order, actor, kind, order.price);
  }

  OrderEvent _event(Order order, Member? actor, String kind, [String? note]) {
    final event = OrderEvent(
      _store.ids.next(),
      _store.now,
      _roleOf(order, actor),
      kind,
      note ?? '',
    );
    order.events.add(event);
    return event;
  }

  static String _roleOf(Order order, Member? actor) => switch (actor) {
    null => 'clock',
    _ when actor == order.buyer => 'buyer',
    _ when actor == order.seller => 'seller',
    _ => 'staff',
  };

  void _write(
    Order order,
    Member? actor,
    String kind,
    int amount, {
    String? note,
  }) {
    if (kind != 'began') {
      order.version++;
    }
    _event(order, actor, kind, note);
    _talks.happened(
      'order_$kind',
      item: order.item,
      buyer: order.buyer,
      actor: actor,
      offer: order.offer,
      order: order,
      amount: amount,
    );
  }

  // The clock

  /// Does everything that is due by [until], each at its own moment and the
  /// earliest first, however long nobody looked.
  void runClock(DateTime until) {
    while (true) {
      Offer? offer;
      Order? order;
      DateTime? due;
      for (final one in _store.offers.values) {
        if (one.state == 'open' &&
            !one.expiresAt.isAfter(until) &&
            (due == null || one.expiresAt.isBefore(due))) {
          (offer, order, due) = (one, null, one.expiresAt);
        }
      }
      for (final one in _store.orders.values) {
        final at = one.due;
        if (at != null &&
            !at.isAfter(until) &&
            (due == null || at.isBefore(due))) {
          (offer, order, due) = (null, one, at);
        }
      }
      if (due == null) {
        _store.now = until;
        return;
      }
      _store.now = due;
      if (offer != null) {
        offer.state = 'expired';
        _tellOffer('offer_expired', offer, null);
      } else if (order!.state == 'sent') {
        right(null, order);
      } else {
        cancel(null, order);
      }
    }
  }

  // Answers

  Json orderView(Order order, Member reader) {
    final buying = reader == order.buyer;
    final late = order.due != null && !_store.now.isBefore(order.due!);
    final can = switch (order.state) {
      'to_pay' => [if (buying && !late) 'pay', 'cancel'],
      'held' => buying ? [if (late) 'cancel'] : ['cancel', 'send'],
      'sent' => [
        if (buying) ...['right', 'problem'],
      ],
      'problem' => [if (buying) 'right'],
      'done' => [if (buying) 'pass'],
      _ => const <String>[],
    };
    final seesAddress =
        buying || const {'held', 'sent', 'problem'}.contains(order.state);
    return {
      'id': order.id,
      'item': itemShort(order.item),
      'buyer': personView(order.buyer),
      'seller': personView(order.seller),
      'side': buying ? 'buying' : 'selling',
      'state': order.state,
      'price': order.price,
      'postage': order.postage,
      'fee': order.fee,
      'total': order.total,
      'refunded': order.refunded,
      if (seesAddress) 'address': ?order.address,
      'tracking': ?order.tracking,
      'version': order.version,
      'createdAt': time(order.createdAt),
      'payBy': time(order.payBy),
      'paidAt': ?timeOrNull(order.paidAt),
      'sendBy': ?timeOrNull(order.sendBy),
      'sentAt': ?timeOrNull(order.sentAt),
      'settleBy': ?timeOrNull(order.settleBy),
      'closedAt': ?timeOrNull(order.closedAt),
      'events': [
        for (final event in order.events)
          {
            'at': time(event.at),
            'actor': event.actor,
            'kind': event.kind,
            if (event.note.isNotEmpty) 'note': event.note,
          },
      ],
      'can': can,
    };
  }

  Json orders(Member member, String? side, String? cursor) {
    if (side != 'buying' && side != 'selling') {
      throw Problem.field('side', 'format');
    }
    final places = {
      for (final (index, order) in _store.orders.values.indexed) order: index,
    };
    final page = pageOf(
      _store.orders.values.where(
        (order) => (side == 'buying' ? order.buyer : order.seller) == member,
      ),
      (order) => (order.createdAt.millisecondsSinceEpoch, places[order]!),
      cursor,
    );
    return {
      'orders': [for (final order in page.rows) orderView(order, member)],
      'next': ?page.next,
    };
  }

  Json walletView(Member member) {
    final account = Ledger.wallet(member.id);
    final held = _store.orders.values
        .where((order) => order.seller == member)
        .where(
          (order) => const {'held', 'sent', 'problem'}.contains(order.state),
        )
        .fold(0, (sum, order) => sum + order.price + order.postage);
    return {
      'free': _ledger.balance(account),
      'held': held,
      'lines': [
        for (final transfer
            in _ledger.transfers.reversed
                .where((one) => one.lines.containsKey(account))
                .take(100))
          {
            'at': time(transfer.at),
            'kind': transfer.kind,
            'amount': transfer.lines[account],
            'orderId': ?transfer.orderId,
          },
      ],
    };
  }
}
