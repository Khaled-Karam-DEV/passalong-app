import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/parts/look.dart';
import 'package:passalong/parts/stamp.dart';

/// Pictures per point: a hair of a letter is several pixels wide.
const double _sharp = 8;

void main() {
  // The rings are drawn 1.5 and 5.5 from the edge. Just inside the inner one
  // there must be paper all around, or a letter stands on the ring.
  for (final (language, name) in const <(String, String)>[
    ('en', 'Nadia'),
    ('en', 'Tomás'),
    ('ar', 'يوسف'),
  ]) {
    testWidgets('no letter of $name touches the ring of the stamp', (
      WidgetTester tester,
    ) async {
      final lens = GlobalKey();
      final wrong = <String>[];
      for (final diameter in const <double>[40, 56, 72]) {
        for (var month = 1; month <= 12; month++) {
          await tester.pumpWidget(
            MaterialApp(
              theme: lightTheme(),
              locale: Locale(language),
              localizationsDelegates: Texts.localizationsDelegates,
              supportedLocales: Texts.supportedLocales,
              home: Center(
                child: RepaintBoundary(
                  key: lens,
                  child: OwnerStamp(
                    owner: Owner(
                      name: name,
                      town: '',
                      since: DateTime(2026, month, 15),
                    ),
                    onManila: true,
                    diameter: diameter,
                  ),
                ),
              ),
            ),
          );
          final box = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(lens),
          );
          final touched = await tester.runAsync(() async {
            final image = await box.toImage(pixelRatio: _sharp);
            final bytes = (await image.toByteData())!;
            final width = image.width;
            image.dispose();
            final middle = Offset(width / 2, width / 2);
            final inside = (diameter / 2 - 5.5 - 0.45 - 0.5) * _sharp;
            var count = 0;
            for (var step = 0; step < 720; step++) {
              final at =
                  middle +
                  Offset.fromDirection(step * 3.14159265 / 360, inside);
              final pixel = (at.dy.round() * width + at.dx.round()) * 4;
              if (bytes.getUint8(pixel + 3) > 40) {
                count++;
              }
            }
            return count;
          });
          if (touched! > 0) {
            wrong.add('month $month at $diameter: $touched of 720');
          }
        }
      }
      expect(wrong, isEmpty);
    });
  }

  // Keeping away from the ring is easy with tiny letters. So the date, the
  // smallest text of a stamp, has a least size on the large tag. The Arabic
  // months are longer words.
  for (final (language, least) in const <(String, double)>[
    ('en', 6.8),
    ('ar', 5.2),
  ]) {
    testWidgets('the stamps of the demo can still be read, $language', (
      WidgetTester tester,
    ) async {
      final people =
          jsonDecode(File('assets/demo/people.json').readAsStringSync())
              as List<Object?>;
      expect(people, isNotEmpty);
      final wrong = <String>[];
      for (final person in people.cast<Map<String, Object?>>()) {
        final name = (person['name']! as String).split(' ').first;
        for (var month = 1; month <= 12; month++) {
          await tester.pumpWidget(
            MaterialApp(
              theme: lightTheme(),
              locale: Locale(language),
              localizationsDelegates: Texts.localizationsDelegates,
              supportedLocales: Texts.supportedLocales,
              home: Center(
                child: OwnerStamp(
                  owner: Owner(
                    name: name,
                    town: '',
                    since: DateTime(2026, month, 15),
                  ),
                  onManila: true,
                  diameter: 56,
                ),
              ),
            ),
          );
          final date = find.byType(Text).last;
          final box = tester.renderObject<RenderBox>(date);
          final fitted = tester.renderObject<RenderBox>(find.byType(FittedBox));
          // How much the box makes the words smaller, without the tilt.
          final smaller = box.getTransformTo(fitted).storage[0];
          final size = tester.widget<Text>(date).style!.fontSize! * smaller;
          if (size < least) {
            wrong.add('$name, month $month: ${size.toStringAsFixed(1)}');
          }
        }
      }
      expect(wrong, isEmpty);
    });
  }
}
