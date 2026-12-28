import 'item_models.dart';
import 'json_parse.dart';
import 'people_models.dart';

/// What the buyer said is wrong, and how it ended.
class Trouble {
  const Trouble({
    required this.reason,
    required this.words,
    required this.photos,
    required this.state,
    required this.at,
    required this.canAddPhotos,
    this.decision,
    this.refund = 0,
    this.note = '',
  });

  factory Trouble.fromJson(Object? json) {
    final map = asJsonMap(json, 'Trouble');
    return Trouble(
      reason: readString(map, 'reason'),
      words: readString(map, 'words'),
      photos: asJsonList(
        map['photos'],
        'photos',
      ).map(Photo.fromJson).toList(growable: false),
      state: readString(map, 'state'),
      at: DateTime.parse(readString(map, 'at')),
      canAddPhotos: readBool(map, 'canAddPhotos'),
      decision: readOptionalString(map, 'decision'),
      refund: readOptionalInt(map, 'refund') ?? 0,
      note: readOptionalString(map, 'note') ?? '',
    );
  }

  final String reason;
  final String words;
  final List<Photo> photos;
  final String state;
  final DateTime at;
  final bool canAddPhotos;
  final String? decision;
  final int refund;
  final String note;
}

class Review {
  const Review({
    required this.stars,
    required this.words,
    required this.at,
    required this.by,
    required this.afterBuying,
  });

  factory Review.fromJson(Object? json) {
    final map = asJsonMap(json, 'Review');
    return Review(
      stars: readInt(map, 'stars'),
      words: readString(map, 'words'),
      at: DateTime.parse(readString(map, 'at')),
      by: Person.fromJson(map['by']),
      afterBuying: readString(map, 'side') == 'buying',
    );
  }

  final int stars;
  final String words;
  final DateTime at;
  final Person by;
  final bool afterBuying;
}

/// Problem and reviews of one order, as one of the two sees them.
class Trust {
  const Trust({
    required this.canReview,
    this.trouble,
    this.mine,
    this.theirs,
    this.reviewUntil,
  });

  factory Trust.fromJson(Object? json) {
    final map = asJsonMap(json, 'Trust');
    final until = readOptionalString(map, 'reviewUntil');
    return Trust(
      canReview: readBool(map, 'canReview'),
      trouble: _maybe(map['trouble'], Trouble.fromJson),
      mine: _maybe(map['mine'], Review.fromJson),
      theirs: _maybe(map['theirs'], Review.fromJson),
      reviewUntil: until == null ? null : DateTime.parse(until),
    );
  }

  final bool canReview;
  final Trouble? trouble;
  final Review? mine;
  final Review? theirs;
  final DateTime? reviewUntil;
}

class ReviewList {
  const ReviewList({
    required this.count,
    required this.average,
    required this.rows,
    this.next,
  });

  factory ReviewList.fromJson(Object? json) {
    final map = asJsonMap(json, 'ReviewList');
    return ReviewList(
      count: readInt(map, 'count'),
      average: readOptionalInt(map, 'average'),
      rows: asJsonList(
        map['reviews'],
        'reviews',
      ).map(Review.fromJson).toList(growable: false),
      next: readOptionalString(map, 'next'),
    );
  }

  final int count;

  /// In tenths of a star: 46 is 4.6.
  final int? average;
  final List<Review> rows;
  final String? next;
}

T? _maybe<T>(Object? json, T Function(Object?) parse) =>
    json == null ? null : parse(json);
