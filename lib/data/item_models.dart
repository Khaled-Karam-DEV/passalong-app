import 'json_parse.dart';
import 'people_models.dart';

enum ItemCondition {
  brandNew('new'),
  likeNew('like_new'),
  good('good'),
  worn('worn'),
  forParts('for_parts');

  const ItemCondition(this.wire);

  final String wire;

  static ItemCondition parse(String value) {
    return switch (value) {
      'new' => ItemCondition.brandNew,
      'like_new' => ItemCondition.likeNew,
      'good' => ItemCondition.good,
      'worn' => ItemCondition.worn,
      'for_parts' => ItemCondition.forParts,
      _ => throw UnknownEnumException(value),
    };
  }
}

enum ItemState {
  draft('draft'),
  live('live'),
  reserved('reserved'),
  sold('sold'),
  removed('removed'),
  hidden('hidden');

  const ItemState(this.wire);

  final String wire;

  static ItemState parse(String value) {
    return switch (value) {
      'draft' => ItemState.draft,
      'live' => ItemState.live,
      'reserved' => ItemState.reserved,
      'sold' => ItemState.sold,
      'removed' => ItemState.removed,
      'hidden' => ItemState.hidden,
      _ => throw UnknownEnumException(value),
    };
  }
}

enum ItemSort {
  newest('new'),
  cheap('cheap'),
  dear('dear');

  const ItemSort(this.wire);

  final String wire;
}

class Photo {
  const Photo({required this.id, required this.width, required this.height});

  factory Photo.fromJson(Object? json) {
    final map = asJsonMap(json, 'Photo');
    return Photo(
      id: readString(map, 'id'),
      width: readInt(map, 'width'),
      height: readInt(map, 'height'),
    );
  }

  final String id;
  final int width;
  final int height;

  double get aspectRatio {
    if (width <= 0 || height <= 0) {
      return 1.0;
    }
    return (width / height).clamp(0.6, 1.6);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'width': width,
    'height': height,
  };

  @override
  bool operator ==(Object other) {
    return other is Photo &&
        other.id == id &&
        other.width == width &&
        other.height == height;
  }

  @override
  int get hashCode => Object.hash(id, width, height);
}

class Item {
  const Item({
    required this.id,
    required this.seller,
    required this.title,
    required this.description,
    required this.details,
    required this.postage,
    required this.state,
    required this.mine,
    required this.version,
    required this.createdAt,
    required this.photos,
    required this.owners,
    this.category,
    this.condition,
    this.price,
    this.publishedAt,
    this.saved,
  });

  factory Item.fromJson(Object? json) {
    final map = asJsonMap(json, 'Item');
    final rawCondition = readOptionalString(map, 'condition');
    return Item(
      id: readString(map, 'id'),
      seller: Person.fromJson(map['seller']),
      title: readString(map, 'title'),
      description: readString(map, 'description'),
      category: readOptionalString(map, 'category'),
      condition: rawCondition == null
          ? null
          : ItemCondition.parse(rawCondition),
      details: readStringMap(map, 'details'),
      price: readOptionalInt(map, 'price'),
      postage: readInt(map, 'postage'),
      state: ItemState.parse(readString(map, 'state')),
      mine: readBool(map, 'mine'),
      saved: map['saved'] == null ? null : readBool(map, 'saved'),
      version: readInt(map, 'version'),
      createdAt: readDateTime(map, 'createdAt'),
      publishedAt: readOptionalDateTime(map, 'publishedAt'),
      photos: List<Photo>.unmodifiable(
        asJsonList(map['photos'], 'photos').map(Photo.fromJson),
      ),
      owners: List<Owner>.unmodifiable(
        asJsonList(map['owners'], 'owners').map(Owner.fromJson),
      ),
    );
  }

  final String id;
  final Person seller;
  final String title;
  final String description;
  final String? category;
  final ItemCondition? condition;
  final Map<String, String> details;
  final int? price;
  final int postage;
  final ItemState state;
  final bool mine;

  /// Null for somebody who cannot save it.
  final bool? saved;
  final int version;
  final DateTime createdAt;
  final DateTime? publishedAt;
  final List<Photo> photos;
  final List<Owner> owners;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'seller': seller.toJson(),
    'title': title,
    'description': description,
    if (category != null) 'category': category,
    if (condition != null) 'condition': condition!.wire,
    'details': details,
    if (price != null) 'price': price,
    'postage': postage,
    'state': state.wire,
    'mine': mine,
    'saved': ?saved,
    'version': version,
    'createdAt': createdAt.toIso8601String(),
    if (publishedAt != null) 'publishedAt': publishedAt!.toIso8601String(),
    'photos': photos.map((Photo p) => p.toJson()).toList(),
    'owners': owners.map((Owner o) => o.toJson()).toList(),
  };
}

class ItemCard {
  const ItemCard({
    required this.id,
    required this.title,
    required this.price,
    required this.condition,
    required this.category,
    required this.state,
    required this.town,
    required this.publishedAt,
    this.photo,
  });

  factory ItemCard.fromJson(Object? json) {
    final map = asJsonMap(json, 'ItemCard');
    final rawPhoto = map['photo'];
    return ItemCard(
      id: readString(map, 'id'),
      title: readString(map, 'title'),
      price: readInt(map, 'price'),
      condition: ItemCondition.parse(readString(map, 'condition')),
      category: readString(map, 'category'),
      state: ItemState.parse(readString(map, 'state')),
      town: readString(map, 'town'),
      publishedAt: readDateTime(map, 'publishedAt'),
      photo: rawPhoto == null ? null : Photo.fromJson(rawPhoto),
    );
  }

  final String id;
  final String title;
  final int price;
  final ItemCondition condition;
  final String category;
  final ItemState state;
  final String town;
  final DateTime publishedAt;
  final Photo? photo;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'price': price,
    'condition': condition.wire,
    'category': category,
    'state': state.wire,
    'town': town,
    'publishedAt': publishedAt.toIso8601String(),
    if (photo != null) 'photo': photo!.toJson(),
  };
}

class ItemCards {
  const ItemCards({required this.items, this.next, this.similar = false});

  factory ItemCards.fromJson(Object? json) {
    final map = asJsonMap(json, 'ItemCards');
    return ItemCards(
      items: readLenientList(map, 'items', ItemCard.fromJson),
      next: readOptionalString(map, 'next'),
      similar: readOptionalBool(map, 'similar'),
    );
  }

  final List<ItemCard> items;
  final String? next;
  final bool similar;

  Map<String, Object?> toJson() => <String, Object?>{
    'items': items.map((ItemCard c) => c.toJson()).toList(),
    if (next != null) 'next': next,
    'similar': similar,
  };
}

class ItemList {
  const ItemList({required this.items, this.next});

  factory ItemList.fromJson(Object? json) {
    final map = asJsonMap(json, 'ItemList');
    return ItemList(
      items: readLenientList(map, 'items', Item.fromJson),
      next: readOptionalString(map, 'next'),
    );
  }

  final List<Item> items;
  final String? next;
}
