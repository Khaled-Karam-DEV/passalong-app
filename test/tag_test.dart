import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/parts/look.dart';
import 'package:passalong/parts/tag.dart';
import 'package:passalong/parts/tokens.dart';

/// Where one can look through the tag: the middle of the clear spot in the
/// middle row of its paper.
Future<Offset> _holeOf(WidgetTester tester, TagPainter painter, Size size) =>
    tester
        .runAsync(() async {
          final recorder = ui.PictureRecorder();
          painter.paint(Canvas(recorder), size);
          final image = await recorder.endRecording().toImage(
            size.width.round(),
            size.height.round(),
          );
          final data = (await image.toByteData())!;
          image.dispose();
          final y = size.height ~/ 2;
          bool clear(int x) =>
              data.getUint8((y * size.width.round() + x) * 4 + 3) == 0;
          // Clear spots with paper or ring on both sides.
          final inside =
              <int>[
                for (var x = 1; x < size.width - 1; x++)
                  if (clear(x)) x,
              ].where((x) {
                final before = Iterable<int>.generate(
                  x,
                ).any((one) => !clear(one));
                final after = Iterable<int>.generate(
                  size.width.round() - x,
                  (one) => x + one,
                ).any((one) => !clear(one));
                return before && after;
              });
          // A pixel is one wide, so its middle is half a point further.
          return Offset((inside.first + inside.last + 1) / 2, size.height / 2);
        })
        .then((hole) => hole!);

void main() {
  Widget wrap(
    Widget child, {
    TextDirection direction = TextDirection.ltr,
    ThemeData? theme,
    bool disableAnimations = false,
  }) {
    return MaterialApp(
      theme: theme ?? lightTheme(),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Directionality(
          textDirection: direction,
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    );
  }

  testWidgets('exposes price, old price, and owners in semantics', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();
    final owners = <Owner>[
      Owner(name: 'Nadia', town: 'Bristol', since: DateTime.utc(2025, 4, 1)),
    ];

    await tester.pumpWidget(
      wrap(
        Tag(
          text: r'$40',
          oldPrice: r'$55',
          size: TagSize.large,
          owners: owners,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final semantics = tester.getSemantics(find.byType(Tag));
    expect(semantics.label, contains(r'Price $40, before $55'));
    expect(semantics.label, contains('Nadia'));

    final textWidget = tester.widget<Text>(find.text(r'$40'));
    expect(textWidget.style?.fontFamily, 'Kalam');
    expect(textWidget.style?.fontWeight, FontWeight.w700);
    handle.dispose();
  });

  testWidgets('mirrors geometry and padding in right-to-left', (
    WidgetTester tester,
  ) async {
    const sampleSize = Size(160, 64);

    await tester.pumpWidget(wrap(const Tag(text: r'$40')));
    final ltrPaint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(Tag),
        matching: find.byWidgetPredicate(
          (Widget w) => w is CustomPaint && w.painter is TagPainter,
        ),
      ),
    );
    final ltrPainter = ltrPaint.painter! as TagPainter;
    final ltrHole = await _holeOf(tester, ltrPainter, sampleSize);
    final ltrPadding = tester.widget<Padding>(
      find
          .descendant(of: find.byType(Tag), matching: find.byType(Padding))
          .first,
    );
    final ltrResolved = ltrPadding.padding.resolve(TextDirection.ltr);

    expect(ltrPainter.textDirection, TextDirection.ltr);
    expect(ltrHole.dx, lessThan(sampleSize.width / 2));
    expect(ltrResolved.left, greaterThan(ltrResolved.right));

    await tester.pumpWidget(
      wrap(const Tag(text: r'$40'), direction: TextDirection.rtl),
    );
    final rtlPaint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(Tag),
        matching: find.byWidgetPredicate(
          (Widget w) => w is CustomPaint && w.painter is TagPainter,
        ),
      ),
    );
    final rtlPainter = rtlPaint.painter! as TagPainter;
    final rtlHole = await _holeOf(tester, rtlPainter, sampleSize);
    final rtlPadding = tester.widget<Padding>(
      find
          .descendant(of: find.byType(Tag), matching: find.byType(Padding))
          .first,
    );
    final rtlResolved = rtlPadding.padding.resolve(TextDirection.rtl);

    expect(rtlPainter.textDirection, TextDirection.rtl);
    expect(rtlHole.dx, greaterThan(sampleSize.width / 2));
    expect(ltrHole.dx + rtlHole.dx, closeTo(sampleSize.width, 0.001));
    expect(rtlResolved.right, greaterThan(rtlResolved.left));
  });

  testWidgets('large tag swings once unless disableAnimations is true', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap(const Tag(text: r'$40', size: TagSize.large)));
    await tester.pump(const Duration(milliseconds: 270));
    final midTransform = tester.widget<Transform>(
      find.descendant(of: find.byType(Tag), matching: find.byType(Transform)),
    );
    expect(midTransform.transform, isNot(equals(Matrix4.identity())));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      wrap(
        Tag(key: UniqueKey(), text: r'$40', size: TagSize.large),
        disableAnimations: true,
      ),
    );
    await tester.pump(const Duration(milliseconds: 270));
    final stillTransform = tester.widget<Transform>(
      find.descendant(of: find.byType(Tag), matching: find.byType(Transform)),
    );
    expect(stillTransform.transform, equals(Matrix4.identity()));
  });

  testWidgets('uses dark ink tokens in dark theme', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const Tag(text: r'$12', size: TagSize.small),
        theme: darkTheme(),
      ),
    );

    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(Tag),
        matching: find.byWidgetPredicate(
          (Widget w) => w is CustomPaint && w.painter is TagPainter,
        ),
      ),
    );
    final painter = paint.painter! as TagPainter;
    expect(painter.ink.tag, Ink.dark.tag);
  });
}
