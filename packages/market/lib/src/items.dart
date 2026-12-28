import 'call.dart';
import 'data.dart';
import 'deals.dart';
import 'picture_size.dart';
import 'problem.dart';
import 'store.dart';
import 'text.dart';
import 'views.dart';

/// Things that people put up, their photos, and who keeps an eye on them.
class Items {
  Items(this._store, this._deals);

  final Store _store;
  final Deals _deals;

  static const _conditions = {'new', 'like_new', 'good', 'worn', 'for_parts'};
  static final _number = RegExp(r'^-?\d+(\.\d+)?$');

  Json view(Item item, Member? reader) => itemView(
    item,
    reader,
    saved: reader == null || reader.isStaff || reader == item.seller
        ? null
        : _savedOf(reader, item) != null,
  );

  Item visible(String id, Member? reader) {
    final item = _store.find(_store.items, id);
    if (!item.canBeSeenBy(reader)) {
      throw Problem('not_found');
    }
    return item;
  }

  Item own(String id, Member member) {
    final item = _store.find(_store.items, id);
    if (item.state == 'removed' || item.seller != member) {
      throw Problem('not_found');
    }
    return item;
  }

  Json mine(Member member, String? cursor) {
    final page = pageOf(
      _store.items.values.where(
        (item) => item.seller == member && item.state != 'removed',
      ),
      (item) => (item.createdAt.millisecondsSinceEpoch, item.order),
      cursor,
    );
    return {
      'items': [for (final item in page.rows) itemView(item, member)],
      'next': ?page.next,
    };
  }

  Item create(Member member, Call call) {
    member.requireNoStaff();
    final words = _read(call, complete: false);
    _store.limit(
      _store.items.values
          .where((item) => item.seller == member)
          .map((item) => item.createdAt),
      40,
      const Duration(days: 1),
    );
    return add(member, words);
  }

  Item add(Member member, ItemWords words) {
    final item = Item(
      _store.ids.next(),
      member,
      _store.now,
      _store.nextOrder(),
    );
    words.writeTo(item);
    return _store.items[item.id] = item;
  }

  void change(Item item, Call call) {
    if (item.state != 'draft' && item.state != 'live') {
      throw Problem('wrong_state');
    }
    final version = call.number('version');
    if (version == null) {
      throw Problem.field('version', 'missing');
    }
    if (version != item.version) {
      throw Problem('version_old');
    }
    final words = _read(call, complete: item.state == 'live');
    if (words.price != item.price || words.postage != item.postage) {
      _deals.termsChanged(item);
    }
    words.writeTo(item);
    item.version++;
    if (item.state == 'live') {
      _tellPrice(item);
    }
  }

  void publish(Item item) {
    if (item.state != 'draft') {
      throw Problem('wrong_state');
    }
    final missing = {
      if (item.title.isEmpty) 'title': 'missing',
      if (item.category == null) 'category': 'missing',
      if (item.condition == null) 'condition': 'missing',
      if (item.price == null) 'price': 'missing',
      if (item.photos.isEmpty) 'photos': 'missing',
    };
    if (missing.isNotEmpty) {
      throw Problem.invalid(missing);
    }
    item.become('live');
    item.publishedAt = _store.now;
    _tellPrice(item);
  }

  void unpublish(Item item) {
    if (item.state != 'live') {
      throw Problem('wrong_state');
    }
    item.become('draft');
    _deals.termsChanged(item);
  }

  void remove(Item item) {
    if (item.state != 'draft' && item.state != 'live') {
      throw Problem('wrong_state');
    }
    item.become('removed');
    _deals.termsChanged(item);
  }

  // Photos

  Photo readPhoto(Upload? upload) {
    if (upload == null || upload.bytes.isEmpty) {
      throw Problem.field('photo', 'missing');
    }
    if (upload.bytes.length > _store.rules.photoBytesMax) {
      throw Problem.field('photo', 'too_large');
    }
    final size = pictureSize(upload.bytes);
    if (size == null) {
      throw Problem('photo_bad');
    }
    return Photo(_store.ids.next(), size.width, size.height, upload.bytes);
  }

  void addPhoto(Item item, Upload? upload) {
    _photosMayChange(item);
    if (item.photos.length >= _store.rules.photosMax) {
      throw Problem.field('photo', 'too_large');
    }
    final photo = readPhoto(upload);
    _store.photos[photo.id] = photo;
    item.photos.add(photo);
  }

  void orderPhotos(Item item, Call call) {
    final ids = call.fields['ids'];
    if (ids is! List<Object?>) {
      throw Problem.field('ids', 'missing');
    }
    _photosMayChange(item);
    final byId = {for (final photo in item.photos) photo.id: photo};
    if (ids.length != byId.length ||
        ids.toSet().length != ids.length ||
        !ids.every(byId.containsKey)) {
      throw Problem.field('ids', 'unknown');
    }
    item.photos
      ..clear()
      ..addAll([for (final id in ids) byId[id]!]);
  }

  void removePhoto(Item item, String photoId) {
    _photosMayChange(item);
    final at = item.photos.indexWhere((photo) => photo.id == photoId);
    if (at < 0) {
      throw Problem('not_found');
    }
    if (item.state == 'live' && item.photos.length == 1) {
      throw Problem('wrong_state');
    }
    item.photos.removeAt(at);
    _store.photos.remove(photoId);
  }

  void _photosMayChange(Item item) {
    if (item.state != 'draft' && item.state != 'live') {
      throw Problem('wrong_state');
    }
  }

  // Saved

  Saved? _savedOf(Member member, Item item) => _store.saved
      .where((row) => row.member == member && row.item == item)
      .firstOrNull;

  void save(Member member, String id) {
    member.requireNoStaff();
    final item = visible(id, null);
    if (item.seller == member) {
      throw Problem('own_item');
    }
    if (_savedOf(member, item) != null) {
      return;
    }
    if (_store.saved.where((row) => row.member == member).length >= 500) {
      throw Problem.tooMany(60);
    }
    _store.saved.add(
      Saved(member, item, item.price!, _store.now, _store.nextOrder()),
    );
  }

  void forget(Member member, String id) => _store.saved.removeWhere(
    (row) => row.member == member && row.item.id == id,
  );

  Json savedList(Member member, String? cursor) {
    final page = pageOf(
      _store.saved.where((row) => row.member == member && row.item.isPublic),
      (row) => (row.at.millisecondsSinceEpoch, row.order),
      cursor,
    );
    return {
      'items': [for (final row in page.rows) cardView(row.item)],
      'next': ?page.next,
    };
  }

  /// Whoever saved it at a higher price hears of the lower one, once.
  void _tellPrice(Item item) {
    final price = item.price!;
    for (final row in _store.saved) {
      if (row.item != item || row.toldPrice <= price) {
        continue;
      }
      row.toldPrice = price;
      _store.news.removeWhere(
        (news) =>
            news.reader == row.member &&
            news.item == item &&
            news.kind == 'price_down' &&
            !news.seen,
      );
      _store.news.add(
        News(
          _store.ids.next(),
          row.member,
          'price_down',
          _store.now,
          item,
          amount: price,
        ),
      );
      _store.tell?.call(row.member, {'kind': 'news', 'itemId': item.id});
    }
  }

  // Reports

  void report(Member member, String id, Call call) {
    final reason = oneOf(call, 'reason', const {
      'not_allowed',
      'fake',
      'wrong_words',
      'rude',
      'other',
    });
    final words = maybeWords(call, 'words', 1000);
    final item = _store.find(_store.items, id);
    if (item.seller == member) {
      throw Problem('own_item');
    }
    if (!item.isPublic) {
      throw Problem('not_found');
    }
    _store.limit(
      _store.reports.where((row) => row.by == member).map((row) => row.at),
      20,
      const Duration(days: 1),
    );
    if (!_store.reports.any((row) => row.by == member && row.item == item)) {
      _store.reports.add((
        item: item,
        by: member,
        reason: reason,
        words: words,
        at: _store.now,
      ));
    }
  }

  // The words of an item

  ItemWords _read(Call call, {required bool complete}) {
    final rules = _store.rules;
    final errors = <String, String>{};
    final title = cleanLine(call.text('title') ?? '');
    if (title.length > rules.titleMax) {
      errors['title'] = 'too_long';
    } else if (complete && title.isEmpty) {
      errors['title'] = 'missing';
    }
    final description = cleanLines(call.text('description') ?? '');
    if (description.length > rules.descriptionMax) {
      errors['description'] = 'too_long';
    }
    final category = _orNull(call.text('category'));
    final spec = _store.data.categories
        .where((row) => row['slug'] == category)
        .firstOrNull;
    if (category == null) {
      if (complete) {
        errors['category'] = 'missing';
      }
    } else if (spec == null) {
      errors['category'] = 'unknown';
    }
    final condition = _orNull(call.text('condition'));
    if (condition == null) {
      if (complete) {
        errors['condition'] = 'missing';
      }
    } else if (!_conditions.contains(condition)) {
      errors['condition'] = 'unknown';
    }
    final price = call.number('price');
    if (price == null) {
      if (complete) {
        errors['price'] = 'missing';
      }
    } else if (price < rules.priceMin || price > rules.priceMax) {
      errors['price'] = price < rules.priceMin ? 'too_small' : 'too_large';
    }
    final postage = call.number('postage') ?? 0;
    if (postage < 0 || postage > rules.postageMax) {
      errors['postage'] = postage < 0 ? 'too_small' : 'too_large';
    }
    final details = _readDetails(call, category, spec, errors);
    if (errors.isNotEmpty) {
      throw Problem.invalid(errors);
    }
    return ItemWords(
      title,
      description,
      category,
      condition,
      details,
      price,
      postage,
    );
  }

  static String? _orNull(String? text) {
    final value = text?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  Map<String, String> _readDetails(
    Call call,
    String? category,
    Row? spec,
    Map<String, String> errors,
  ) {
    final raw = call.fields['details'];
    if (raw != null && raw is! Row) {
      throw Problem.field('details', 'format');
    }
    final given = (raw as Row?) ?? const {};
    if (given.length > 20) {
      errors['details'] = 'too_long';
      return const {};
    }
    if (category != null && spec == null) {
      return const {};
    }
    final known = {
      for (final row in (spec?['details'] as List<Object?>? ?? const []))
        (row! as Row)['key']! as String: row as Row,
    };
    final clean = <String, String>{};
    for (final MapEntry(:key, :value) in given.entries) {
      final detail = known[key];
      final text = value is String ? cleanLine(value) : null;
      final choices = detail?['choices'] as List<Object?>? ?? const [];
      final wrong = switch (detail?['kind']) {
        null => 'unknown',
        _ when text == null => 'missing',
        _ when text.length > 100 => 'too_long',
        'number' when !_number.hasMatch(text) => 'format',
        'choice' when !choices.any((one) => (one! as Row)['key'] == text) =>
          'unknown',
        _ => null,
      };
      if (wrong != null) {
        errors['details.$key'] = wrong;
      } else {
        clean[key] = text!;
      }
    }
    return Map.unmodifiable(clean);
  }

  /// The same thing again, from the one who bought it.
  Item passOn(Member member, Item old) {
    final there = _store.items.values
        .where(
          (item) =>
              item.passedFrom == old &&
              item.seller == member &&
              item.state != 'removed',
        )
        .firstOrNull;
    if (there != null) {
      return there;
    }
    return add(
      member,
      ItemWords(
        old.title,
        old.description,
        old.category,
        old.condition,
        old.details,
        null,
        0,
      ),
    )..passedFrom = old;
  }
}

/// What a person wrote about a thing, checked and cleaned.
class ItemWords {
  const ItemWords(
    this.title,
    this.description,
    this.category,
    this.condition,
    this.details,
    this.price,
    this.postage,
  );

  final String title;
  final String description;
  final String? category;
  final String? condition;
  final Map<String, String> details;
  final int? price;
  final int postage;

  void writeTo(Item item) {
    item
      ..title = title
      ..description = description
      ..category = category
      ..condition = condition
      ..details = details
      ..price = price
      ..postage = postage;
  }
}

String oneOf(Call call, String name, Set<String> allowed) {
  final value = call.text(name);
  if (value == null || value.isEmpty) {
    throw Problem.field(name, 'missing');
  }
  if (!allowed.contains(value)) {
    throw Problem.field(name, 'unknown');
  }
  return value;
}

String maybeWords(Call call, String name, int most) {
  final words = cleanLines(call.text(name) ?? '');
  if (words.length > most) {
    throw Problem.field(name, 'too_long');
  }
  return words;
}

String neededWords(Call call, String name, int most) {
  final words = maybeWords(call, name, most);
  if (words.isEmpty) {
    throw Problem.field(name, 'missing');
  }
  return words;
}
