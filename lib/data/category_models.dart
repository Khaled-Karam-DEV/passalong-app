import 'dart:ui';

import 'json_parse.dart';

class Names {
  const Names({required this.en, required this.ar});

  factory Names.fromJson(Object? json) {
    final map = asJsonMap(json, 'Names');
    return Names(en: readString(map, 'en'), ar: readString(map, 'ar'));
  }

  final String en;
  final String ar;

  String forLocale(Locale locale) => locale.languageCode == 'ar' ? ar : en;

  Map<String, Object?> toJson() => <String, Object?>{'en': en, 'ar': ar};

  @override
  bool operator ==(Object other) {
    return other is Names && other.en == en && other.ar == ar;
  }

  @override
  int get hashCode => Object.hash(en, ar);
}

enum DetailKind {
  text('text'),
  number('number'),
  choice('choice');

  const DetailKind(this.wire);

  final String wire;

  static DetailKind parse(String value) {
    return switch (value) {
      'text' => DetailKind.text,
      'number' => DetailKind.number,
      'choice' => DetailKind.choice,
      _ => throw UnknownEnumException(value),
    };
  }
}

class DetailChoice {
  const DetailChoice({required this.key, required this.names});

  factory DetailChoice.fromJson(Object? json) {
    final map = asJsonMap(json, 'DetailChoice');
    return DetailChoice(
      key: readString(map, 'key'),
      names: Names.fromJson(map['names']),
    );
  }

  final String key;
  final Names names;

  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'names': names.toJson(),
  };
}

class CategoryDetail {
  const CategoryDetail({
    required this.key,
    required this.names,
    required this.kind,
    this.choices = const <DetailChoice>[],
  });

  factory CategoryDetail.fromJson(Object? json) {
    final map = asJsonMap(json, 'CategoryDetail');
    final rawChoices = map['choices'];
    final List<DetailChoice> choices;
    if (rawChoices == null) {
      choices = const <DetailChoice>[];
    } else {
      choices = List<DetailChoice>.unmodifiable(
        asJsonList(rawChoices, 'choices').map(DetailChoice.fromJson),
      );
    }
    return CategoryDetail(
      key: readString(map, 'key'),
      names: Names.fromJson(map['names']),
      kind: DetailKind.parse(readString(map, 'kind')),
      choices: choices,
    );
  }

  final String key;
  final Names names;
  final DetailKind kind;
  final List<DetailChoice> choices;
}

class Category {
  const Category({
    required this.slug,
    required this.names,
    required this.details,
    this.parent,
  });

  factory Category.fromJson(Object? json) {
    final map = asJsonMap(json, 'Category');
    return Category(
      slug: readString(map, 'slug'),
      parent: readOptionalString(map, 'parent'),
      names: Names.fromJson(map['names']),
      details: readLenientList(map, 'details', CategoryDetail.fromJson),
    );
  }

  final String slug;
  final String? parent;
  final Names names;
  final List<CategoryDetail> details;
}

class Categories {
  const Categories({required this.categories});

  factory Categories.fromJson(Object? json) {
    final map = asJsonMap(json, 'Categories');
    return Categories(
      categories: readLenientList(map, 'categories', Category.fromJson),
    );
  }

  final List<Category> categories;
}
