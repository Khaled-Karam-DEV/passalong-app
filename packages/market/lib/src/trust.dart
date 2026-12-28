import 'call.dart';
import 'deals.dart';
import 'items.dart';
import 'problem.dart';
import 'store.dart';
import 'talks.dart';
import 'views.dart';

/// What happens when something is wrong, and what people say afterwards.
class Trust {
  Trust(this._store, this._deals, this._items, this._talks);

  final Store _store;
  final Deals _deals;
  final Items _items;
  final Talks _talks;

  void openTrouble(Member member, Order order, Call call) {
    final reason = oneOf(call, 'reason', const {
      'not_received',
      'not_as_described',
      'damaged',
      'fake',
    });
    final words = neededWords(call, 'words', 1000);
    _deals.problem(member, order, reason);
    _store.troubles[order.id] = Trouble(order, reason, words, _store.now);
  }

  void addPhoto(Member member, Order order, Upload? upload) {
    final trouble = _store.troubles[order.id];
    if (order.state != 'problem' || member != order.buyer || trouble == null) {
      throw Problem('wrong_state');
    }
    if (trouble.photos.length >= 4) {
      throw Problem.field('photo', 'too_large');
    }
    trouble.photos.add(_items.readPhoto(upload));
  }

  /// Only the two people of the order see the photos of a problem.
  Photo photo(Member member, String id) {
    for (final trouble in _store.troubles.values) {
      for (final photo in trouble.photos) {
        if (photo.id == id &&
            (member.isStaff || trouble.order.isParty(member))) {
          return photo;
        }
      }
    }
    throw Problem('not_found');
  }

  DateTime? _until(Order order) =>
      order.state == 'done' || order.state == 'refunded'
      ? order.closedAt!.add(_store.rules.reviewWindow)
      : null;

  bool _isOpen(Order order) {
    final until = _until(order);
    return until != null && _store.now.isBefore(until);
  }

  List<Review> _of(Order order) =>
      _store.reviews.where((review) => review.order == order).toList();

  void review(Member member, Order order, Call call) {
    final stars = call.number('stars');
    if (stars == null || stars < 1 || stars > 5) {
      throw Problem.field(
        'stars',
        stars == null
            ? 'missing'
            : stars < 1
            ? 'too_small'
            : 'too_large',
      );
    }
    final words = maybeWords(call, 'words', 1000);
    final written = _of(order);
    if (!_isOpen(order) || written.any((review) => review.writer == member)) {
      throw Problem('wrong_state');
    }
    final both = written.isNotEmpty;
    _store.reviews.add(
      Review(
        order,
        member,
        stars,
        words,
        _store.now,
        both ? _store.now : _until(order)!,
      ),
    );
    for (final other in written) {
      other.shownAt = _store.now;
    }
    _talks.happened(
      'review_written',
      item: order.item,
      buyer: order.buyer,
      actor: member,
      order: order,
    );
  }

  Json view(Member reader, Order order) {
    final reviews = _of(order);
    final mine = reviews.where((one) => one.writer == reader).firstOrNull;
    final theirs = reviews
        .where((one) => one.writer != reader)
        .where((one) => !one.shownAt.isAfter(_store.now))
        .firstOrNull;
    final trouble = _store.troubles[order.id];
    final open = _isOpen(order);
    return {
      'orderId': order.id,
      if (trouble != null)
        'trouble': {
          'reason': trouble.reason,
          'words': trouble.words,
          'photos': [for (final photo in trouble.photos) photo.toJson()],
          'state': trouble.state,
          'at': time(trouble.at),
          'decision': ?trouble.decision,
          'refund': ?trouble.refund,
          'note': ?trouble.note,
          'closedAt': ?timeOrNull(trouble.closedAt),
          'canAddPhotos':
              trouble.state == 'open' &&
              reader == order.buyer &&
              trouble.photos.length < 4,
        },
      if (mine != null) 'mine': _reviewView(mine),
      if (theirs != null) 'theirs': _reviewView(theirs),
      'canReview': open && mine == null,
      if (open) 'reviewUntil': time(_until(order)!),
    };
  }

  Json _reviewView(Review review) => {
    'stars': review.stars,
    'words': review.words,
    'at': time(review.at),
    'by': personView(review.writer),
    'side': review.writer == review.order.buyer ? 'buying' : 'selling',
  };

  Json about(String memberId, String? cursor) {
    final member = _store.find(_store.members, memberId);
    if (member.closed) {
      throw Problem('not_found');
    }
    final shown = _store.reviews.indexed
        .where((row) => row.$2.about == member)
        .where((row) => !row.$2.shownAt.isAfter(_store.now))
        .toList();
    final page = pageOf(
      shown,
      (row) => (row.$2.shownAt.millisecondsSinceEpoch, row.$1),
      cursor,
    );
    final stars = shown.fold(0, (sum, row) => sum + row.$2.stars);
    return {
      'count': shown.length,
      // Stars times ten, a whole number.
      if (shown.isNotEmpty) 'average': (stars * 10 / shown.length).round(),
      'reviews': [for (final (_, review) in page.rows) _reviewView(review)],
      'next': ?page.next,
    };
  }
}
