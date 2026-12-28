import 'package:flutter/material.dart' hide Ink;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/parts/phone_frame.dart';

import 'visit.dart';
import 'walk.dart';

/// Says what does not fit on the page that is on the screen now.
List<String> whatIsCut(WidgetTester tester) {
  final wrong = <String>[];
  if (tester.takeException() case final Object error) {
    wrong.add('$error'.split('\n').first);
  }
  final window = tester.view.physicalSize.width;
  final frame = window <= PhoneFrame.widest + 80 ? window : PhoneFrame.widest;
  final left = (window - frame) / 2;
  final right = left + frame;
  bool slides(Element one) {
    // A row of small photos may be longer than the page. It is made to slide.
    final around = one.findAncestorStateOfType<ScrollableState>();
    return around != null && around.position.axis == Axis.horizontal;
  }

  for (final one in find.byType(RichText).hitTestable().evaluate()) {
    final text = one.renderObject! as RenderParagraph;
    final words = text.text.toPlainText();
    if (words.trim().isEmpty || slides(one)) {
      continue;
    }
    final box = MatrixUtils.transformRect(
      text.getTransformTo(null),
      Offset.zero & text.size,
    );
    if (box.left < left - 0.5 || box.right > right + 0.5) {
      wrong.add('"$words" is outside: ${box.left} to ${box.right}');
    }
    final isShort =
        text.didExceedMaxLines && text.overflow != TextOverflow.ellipsis;
    if (isShort) {
      wrong.add('"$words" is cut without a sign');
    }
    // A word wider than its box is broken in its middle. Only one that fits
    // into no line may be.
    if (!words.contains(endlessWord) &&
        text.size.width + 0.5 < text.getMinIntrinsicWidth(double.infinity) &&
        text.overflow != TextOverflow.ellipsis) {
      wrong.add('"$words" is broken inside a word');
    }
  }
  for (final one
      in find
          .byWidgetPredicate(
            (Widget widget) =>
                widget is ButtonStyleButton || widget is IconButton,
          )
          .hitTestable()
          .evaluate()) {
    final box = tester.getRect(find.byElementPredicate((it) => it == one));
    if (!slides(one) && (box.left < left - 0.5 || box.right > right + 0.5)) {
      wrong.add('${one.widget} is outside: ${box.left} to ${box.right}');
    }
  }
  return wrong;
}

void main() {
  for (final language in const <String>['en', 'ar']) {
    testWidgets('every page fits in every window ($language)', (tester) async {
      final visit = await Visit.begin(tester, language: language);
      final wrong = <String>[];
      final seen = <String>{};
      await Walk(visit).everywhere((String page) async {
        seen.add(page);
        for (final (size, letters) in const <(Size, double)>[
          // So high that nothing is left out below.
          (Size(320, 6000), 1),
          (Size(320, 9000), 2),
          (Size(375, 6000), 1),
          (Size(600, 6000), 1),
          (Size(768, 6000), 1),
          (Size(820, 6000), 1),
          (Size(1024, 6000), 1),
          (Size(1280, 6000), 1),
          (Size(1440, 6000), 1),
          // A small phone as it is, and one on its side.
          (Size(320, 640), 2),
          (Size(740, 360), 1),
        ]) {
          tester.view.physicalSize = size;
          tester.platformDispatcher.textScaleFactorTestValue = letters;
          await tester.pumpAndSettle();
          for (final one in whatIsCut(tester)) {
            wrong.add('$page, $size, x$letters: $one');
          }
        }
        tester.view.physicalSize = const Size(400, 900);
        tester.platformDispatcher.textScaleFactorTestValue = 1;
        await tester.pumpAndSettle();
      });
      expect(seen.length, greaterThan(40));
      expect(wrong, isEmpty, reason: wrong.join('\n'));
      await visit.end();
    });
  }
}
