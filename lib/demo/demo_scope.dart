import 'package:flutter/widgets.dart';

import '../data/session.dart';
import '../data/shop.dart';
import 'demo.dart';

/// Lies over the app only when it runs as a demo.
class DemoScope extends InheritedWidget {
  const DemoScope({
    super.key,
    required this.demo,
    required this.session,
    required this.shop,
    required super.child,
  });

  final Demo demo;
  final Session session;
  final Shop shop;

  /// Nothing with a real server.
  static DemoScope? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DemoScope>();

  @override
  bool updateShouldNotify(DemoScope oldWidget) => demo != oldWidget.demo;
}
