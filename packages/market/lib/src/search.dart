import 'data.dart';
import 'problem.dart';
import 'store.dart';
import 'text.dart';
import 'views.dart';

/// Finds things that are up right now.
class Search {
  Search(this._store);

  final Store _store;

  static const _conditions = {'new', 'like_new', 'good', 'worn', 'for_parts'};

  Json find(Map<String, String> query) {
    final errors = <String, String>{};
    String? text(String name, int most) {
      final value = query[name]?.trim() ?? '';
      if (value.length > most) {
        errors[name] = 'too_long';
      }
      return value.isEmpty ? null : value;
    }

    int? money(String name) {
      final raw = query[name];
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final value = int.tryParse(raw);
      if (value == null || value < 0) {
        errors[name] = value == null ? 'format' : 'too_small';
      }
      return value;
    }

    final asked = text('q', 100);
    final category = text('category', 40);
    final town = text('town', 60);
    final conditions = text('conditions', 60)?.split(',').toSet();
    if (conditions != null && !_conditions.containsAll(conditions)) {
      errors['conditions'] = 'unknown';
    }
    final from = money('priceFrom');
    final to = money('priceTo');
    final sort = query['sort'] ?? 'new';
    if (!const {'new', 'cheap', 'dear'}.contains(sort)) {
      errors['sort'] = 'unknown';
    }
    if (errors.isNotEmpty) {
      throw Problem.invalid(errors);
    }

    final plainTown = town == null ? null : plain(town);
    final live = _store.items.values
        .where(
          (item) =>
              item.state == 'live' &&
              (category == null || item.category == category) &&
              (conditions == null || conditions.contains(item.condition)) &&
              (from == null || item.price! >= from) &&
              (to == null || item.price! <= to) &&
              (plainTown == null || plain(item.seller.town) == plainTown) &&
              (query['seller'] == null || item.seller.id == query['seller']),
        )
        .toList();

    var found = live;
    if (asked != null) {
      final words = wordsOf(plain(asked)).take(8).toList();
      if (words.isEmpty) {
        return {'items': const <Json>[]};
      }
      found = live.where((item) => _has(item, words)).toList();
      if (found.isEmpty && query['cursor'] == null) {
        return _similar(live, plain(asked));
      }
    }
    final page = pageOf(
      found,
      (item) => (
        sort == 'new' ? item.publishedAt!.millisecondsSinceEpoch : item.price!,
        item.order,
      ),
      query['cursor'],
      smallestFirst: sort == 'cheap',
    );
    return {'items': page.rows.map(cardView).toList(), 'next': ?page.next};
  }

  bool _has(Item item, List<String> asked) {
    final words = wordsOf(plain('${item.title} ${item.description}'));
    if (asked.every((one) => words.any((word) => word.startsWith(one)))) {
      return true;
    }
    if (asked.length > 1) {
      return false;
    }
    final names = _store.data.categories
        .where((row) => row['slug'] == item.category)
        .expand((row) => (row['names']! as Row).values);
    return names.any((name) => plain(name! as String).startsWith(asked.single));
  }

  Json _similar(List<Item> live, String asked) {
    final scored = [
      for (final item in live)
        (item: item, score: likeness(asked, wordsOf(plain(item.title)))),
    ].where((row) => row.score >= 0.3).toList();
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0
          ? byScore
          : b.item.publishedAt!.compareTo(a.item.publishedAt!);
    });
    return {
      'items': [for (final row in scored.take(24)) cardView(row.item)],
      if (scored.isNotEmpty) 'similar': true,
    };
  }

  /// Things of the same kind, the nearest price first.
  Json likeIt(Item item) {
    final price = item.price;
    if (item.category == null || price == null) {
      return {'items': const <Json>[]};
    }
    final others = _store.items.values
        .where(
          (other) =>
              other != item &&
              other.state == 'live' &&
              other.category == item.category,
        )
        .toList();
    others.sort((a, b) {
      final near = (a.price! - price).abs().compareTo((b.price! - price).abs());
      return near != 0 ? near : b.publishedAt!.compareTo(a.publishedAt!);
    });
    return {'items': others.take(8).map(cardView).toList()};
  }
}
