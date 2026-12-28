import 'dart:io';
import 'dart:typed_data';

import 'package:market/market.dart';

const String demo = '../../assets/demo';

DemoData readData() => DemoData.read(
  people: File('$demo/people.json').readAsStringSync(),
  items: File('$demo/items.json').readAsStringSync(),
  deals: File('$demo/deals.json').readAsStringSync(),
  categories: File('$demo/categories.json').readAsStringSync(),
);

final DemoData data = readData();
final Uint8List lamp = File('$demo/photos/lamp.jpg').readAsBytesSync();

class TestClock {
  DateTime at = DateTime.utc(2026, 5, 4, 12);
  DateTime call() => at;
  void pass(Duration time) => at = at.add(time);
}

Future<Market> openShop({
  TestClock? clock,
  Journal? journal,
  String seed = 'test',
}) => Market.open(
  data,
  seed: seed,
  clock: (clock ?? TestClock()).call,
  journal: journal,
);
