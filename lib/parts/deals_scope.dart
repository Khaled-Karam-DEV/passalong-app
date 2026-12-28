import 'package:flutter/widgets.dart';

import '../data/deals.dart';

/// The deals of the person who is signed in, for every page of the app.
class DealsScope extends InheritedWidget {
  const DealsScope({super.key, required this.deals, required super.child});

  final Deals deals;

  static Deals of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<DealsScope>();
    assert(scope != null, 'DealsScope is missing above this page.');
    return scope!.deals;
  }

  @override
  bool updateShouldNotify(DealsScope oldWidget) => deals != oldWidget.deals;
}
