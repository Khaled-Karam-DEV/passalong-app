import 'dart:convert';

import 'package:crypto/crypto.dart';

typedef Row = Map<String, Object?>;

/// What the shop looks like when the demo begins.
class DemoData {
  DemoData({
    required this.people,
    required this.items,
    required this.deals,
    required this.categories,
  });

  /// From the four files in `assets/demo`.
  factory DemoData.read({
    required String people,
    required String items,
    required String deals,
    required String categories,
  }) => DemoData(
    people: _rows(jsonDecode(people)),
    items: _rows(jsonDecode(items)),
    deals: _rows(jsonDecode(deals)),
    categories: _rows((jsonDecode(categories) as Row)['categories']),
  );

  final List<Row> people;
  final List<Row> items;
  final List<Row> deals;
  final List<Row> categories;

  /// Changes when the data changes. An old journal does not fit new data.
  late final String mark = sha256
      .convert(utf8.encode(jsonEncode([people, items, deals, categories])))
      .toString()
      .substring(0, 16);

  static List<Row> _rows(Object? json) => (json! as List<Object?>).cast<Row>();
}
