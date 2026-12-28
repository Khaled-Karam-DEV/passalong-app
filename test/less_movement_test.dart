import 'package:flutter_test/flutter_test.dart';

import 'visit.dart';
import 'walk.dart';

void main() {
  for (final less in const <bool>[true, false]) {
    testWidgets(
      less
          ? 'who wants less movement sees every page finished at once'
          : 'for everybody else the tag still swings and the stamp comes down',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: less);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final visit = await Visit.begin(tester);
        final walk = Walk(visit);
        await walk.everywhere((_) async {});
        expect(walk.pictures.length, greaterThan(20));
        if (less) {
          expect(<String, int>{
            for (final MapEntry(key: page, value: count)
                in walk.pictures.entries)
              // Less than a tenth of a second.
              if (count > 6) page: count,
          }, isEmpty);
        } else {
          expect(walk.pictures['thing'], greaterThan(40));
        }
        await visit.end();
      },
    );
  }
}
