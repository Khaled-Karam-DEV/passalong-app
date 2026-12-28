import 'dart:convert';

import 'problem.dart';
import 'store.dart';

/// The answers as JSON, in the shapes of the contract. What is null is left out.
typedef Json = Map<String, Object?>;

String time(DateTime at) => at.toIso8601String();
String? timeOrNull(DateTime? at) => at?.toIso8601String();

Json personView(Member member) => member.closed
    ? {'id': member.id, 'name': '', 'town': ''}
    : {'id': member.id, 'name': member.name, 'town': member.town};

Json meView(Member member) => {
  'id': member.id,
  'email': member.email,
  'name': member.name,
  'town': member.town,
  'language': member.language,
  'role': member.role,
};

Json itemShort(Item item) => {
  'id': item.id,
  'title': item.title,
  'price': ?item.price,
  'state': item.state,
};

Json itemView(Item item, Member? reader, {bool? saved}) => {
  'id': item.id,
  'seller': personView(item.seller),
  'title': item.title,
  'description': item.description,
  'category': ?item.category,
  'condition': ?item.condition,
  'details': item.details,
  'price': ?item.price,
  'postage': item.postage,
  'state': item.state,
  'mine': reader == item.seller,
  'saved': ?saved,
  'version': item.version,
  'createdAt': time(item.createdAt),
  'publishedAt': ?timeOrNull(item.publishedAt),
  'photos': [for (final photo in item.photos) photo.toJson()],
  'owners': _owners(item),
};

/// Everybody who had it, the first one first. Only first names.
List<Json> _owners(Item item) {
  final chain = <Json>[];
  for (Item? step = item; step != null; step = step.passedFrom) {
    final seller = personView(step.seller);
    chain.add({
      'name': (seller['name']! as String).trim().split(' ').first,
      'town': seller['town'],
      'since': time(step.publishedAt ?? step.createdAt),
    });
  }
  return chain.reversed.toList();
}

Json cardView(Item item) => {
  'id': item.id,
  'title': item.title,
  'price': item.price,
  'condition': item.condition,
  'category': item.category,
  'state': item.state,
  'town': item.seller.closed ? '' : item.seller.town,
  'publishedAt': time(item.publishedAt!),
  if (item.photos.isNotEmpty) 'photo': item.photos.first.toJson(),
};

Json offerView(Offer offer, Member reader, DateTime now) => {
  'id': offer.id,
  'item': itemShort(offer.item),
  'buyer': personView(offer.buyer),
  'seller': personView(offer.item.seller),
  'madeBy': offer.maker == offer.buyer ? 'buyer' : 'seller',
  'side': reader == offer.buyer ? 'buying' : 'selling',
  'amount': offer.amount,
  'state': offer.state,
  'createdAt': time(offer.createdAt),
  'expiresAt': time(offer.expiresAt),
  'orderId': ?offer.orderId,
  'can': !offer.isOpenAt(now)
      ? const <String>[]
      : reader == offer.maker
      ? const ['withdraw']
      : const ['accept', 'decline', 'counter'],
};

/// A page of a list. The place where the next page goes on is written with the
/// sort key, so new rows at the top do not move anything.
({List<T> rows, String? next}) pageOf<T>(
  Iterable<T> all,
  (int, int) Function(T row) key,
  String? cursor, {
  bool smallestFirst = false,
}) {
  const size = 24;
  int compare((int, int) a, (int, int) b) {
    final first = a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2);
    return smallestFirst ? first : -first;
  }

  var sorted = all.toList()..sort((a, b) => compare(key(a), key(b)));
  if (cursor != null) {
    final (int, int) from;
    try {
      final parts = utf8.decode(base64Url.decode(cursor)).split('|');
      from = (int.parse(parts[0]), int.parse(parts[1]));
    } on Object {
      throw Problem.field('cursor', 'format');
    }
    sorted = sorted.where((row) => compare(key(row), from) > 0).toList();
  }
  if (sorted.length <= size) {
    return (rows: sorted, next: null);
  }
  final (first, second) = key(sorted[size - 1]);
  return (
    rows: sorted.sublist(0, size),
    next: base64Url.encode(utf8.encode('$first|$second')),
  );
}
