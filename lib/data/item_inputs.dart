import 'item_models.dart';

class ItemDraft {
  const ItemDraft({
    this.title = '',
    this.description = '',
    this.category,
    this.condition,
    this.details = const <String, String>{},
    this.price,
    this.postage = 0,
  });

  factory ItemDraft.fromItem(Item item) {
    return ItemDraft(
      title: item.title,
      description: item.description,
      category: item.category,
      condition: item.condition,
      details: Map<String, String>.from(item.details),
      price: item.price,
      postage: item.postage,
    );
  }

  final String title;
  final String description;
  final String? category;
  final ItemCondition? condition;
  final Map<String, String> details;
  final int? price;
  final int postage;

  /// The item was changed somewhere else too. What this person changed since
  /// [before] stays, everything else is as in [latest].
  ItemDraft over(ItemDraft latest, {required ItemDraft before}) {
    T pick<T>(T mine, T old, T now) => mine == old ? now : mine;
    String words(String mine, String old, String now) =>
        mine.trim() == old.trim() ? now : mine;
    // Details belong to their category, so the two stay together.
    final ownCategory = category != before.category;
    final sameCategory = !ownCategory && latest.category == before.category;
    return ItemDraft(
      title: words(title, before.title, latest.title),
      description: words(description, before.description, latest.description),
      category: pick(category, before.category, latest.category),
      condition: pick(condition, before.condition, latest.condition),
      details: ownCategory
          ? details
          : !sameCategory
          ? latest.details
          : <String, String>{
              for (final key in <String>{
                ...latest.details.keys,
                ...details.keys,
              })
                key: words(
                  details[key] ?? '',
                  before.details[key] ?? '',
                  latest.details[key] ?? '',
                ),
            },
      price: pick(price, before.price, latest.price),
      postage: pick(postage, before.postage, latest.postage),
    );
  }

  ItemDraft copyWith({
    String? title,
    String? description,
    String? category,
    bool clearCategory = false,
    ItemCondition? condition,
    bool clearCondition = false,
    Map<String, String>? details,
    int? price,
    bool clearPrice = false,
    int? postage,
  }) {
    return ItemDraft(
      title: title ?? this.title,
      description: description ?? this.description,
      category: clearCategory ? null : (category ?? this.category),
      condition: clearCondition ? null : (condition ?? this.condition),
      details: details ?? this.details,
      price: clearPrice ? null : (price ?? this.price),
      postage: postage ?? this.postage,
    );
  }

  Map<String, Object?> toCreateJson() {
    final cleanDetails = <String, String>{};
    for (final entry in details.entries) {
      final value = entry.value.trim();
      if (value.isNotEmpty) {
        cleanDetails[entry.key] = value;
      }
    }
    return <String, Object?>{
      if (title.isNotEmpty) 'title': title,
      if (description.isNotEmpty) 'description': description,
      if (category != null && category!.isNotEmpty) 'category': category,
      if (condition != null) 'condition': condition!.wire,
      if (cleanDetails.isNotEmpty) 'details': cleanDetails,
      if (price != null) 'price': price,
      'postage': postage,
    };
  }

  Map<String, Object?> toChangeJson(int version) {
    return <String, Object?>{...toCreateJson(), 'version': version};
  }
}

class SearchQuery {
  const SearchQuery({
    this.q = '',
    this.category,
    this.conditions = const <ItemCondition>{},
    this.priceFrom,
    this.priceTo,
    this.town = '',
    this.seller,
    this.sort = ItemSort.newest,
  });

  final String q;
  final String? category;
  final Set<ItemCondition> conditions;
  final int? priceFrom;
  final int? priceTo;
  final String town;
  final String? seller;
  final ItemSort sort;

  bool get hasFilters {
    return (category != null && category!.isNotEmpty) ||
        conditions.isNotEmpty ||
        priceFrom != null ||
        priceTo != null ||
        town.trim().isNotEmpty ||
        sort != ItemSort.newest;
  }

  int get activeFilterCount {
    var count = 0;
    if (category != null && category!.isNotEmpty) {
      count++;
    }
    if (conditions.isNotEmpty) {
      count++;
    }
    if (priceFrom != null || priceTo != null) {
      count++;
    }
    if (town.trim().isNotEmpty) {
      count++;
    }
    if (sort != ItemSort.newest) {
      count++;
    }
    return count;
  }

  SearchQuery copyWith({
    String? q,
    String? category,
    bool clearCategory = false,
    Set<ItemCondition>? conditions,
    int? priceFrom,
    bool clearPriceFrom = false,
    int? priceTo,
    bool clearPriceTo = false,
    String? town,
    String? seller,
    ItemSort? sort,
  }) {
    return SearchQuery(
      q: q ?? this.q,
      category: clearCategory ? null : (category ?? this.category),
      conditions: conditions ?? this.conditions,
      priceFrom: clearPriceFrom ? null : (priceFrom ?? this.priceFrom),
      priceTo: clearPriceTo ? null : (priceTo ?? this.priceTo),
      town: town ?? this.town,
      seller: seller ?? this.seller,
      sort: sort ?? this.sort,
    );
  }

  Map<String, String> toQueryParameters({String? cursor}) {
    final params = <String, String>{};
    final cleanQ = q.trim();
    if (cleanQ.isNotEmpty) {
      params['q'] = cleanQ;
    }
    if (category != null && category!.isNotEmpty) {
      params['category'] = category!;
    }
    if (conditions.isNotEmpty) {
      final list = conditions.map((ItemCondition c) => c.wire).toList()..sort();
      params['conditions'] = list.join(',');
    }
    if (priceFrom != null) {
      params['priceFrom'] = '$priceFrom';
    }
    if (priceTo != null) {
      params['priceTo'] = '$priceTo';
    }
    final cleanTown = town.trim();
    if (cleanTown.isNotEmpty) {
      params['town'] = cleanTown;
    }
    if (seller != null && seller!.isNotEmpty) {
      params['seller'] = seller!;
    }
    if (sort != ItemSort.newest) {
      params['sort'] = sort.wire;
    }
    if (cursor != null && cursor.isNotEmpty) {
      params['cursor'] = cursor;
    }
    return params;
  }
}
