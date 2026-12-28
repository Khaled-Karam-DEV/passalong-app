// Draws the icon of the app in all sizes. It needs the drawing of Flutter, so
// it runs as a test:
//   flutter test tool/draw_icons.dart
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

const Color _page = Color(0xFFF7F8F7);
const Color _tag = Color(0xFFF0D189);
const Color _ink = Color(0xFF161A18);
const Color _ring = Color(0xFFB4232C);
const Color _string = Color(0xFF4B534F);

/// A price tag with a red ring and a string, on a sheet of 32 by 32.
void _drawTag(Canvas canvas) {
  final tag = Path()
    ..moveTo(11, 6)
    ..lineTo(28, 6)
    ..arcToPoint(const Offset(30, 8), radius: const Radius.circular(2))
    ..lineTo(30, 24)
    ..arcToPoint(const Offset(28, 26), radius: const Radius.circular(2))
    ..lineTo(11, 26)
    ..lineTo(5, 20)
    ..lineTo(5, 12)
    ..close();
  final hole = Path()
    ..addOval(Rect.fromCircle(center: const Offset(12, 16), radius: 2.5));
  final body = Path.combine(PathOperation.difference, tag, hole);
  Paint line(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = width;
  canvas
    ..drawPath(body, Paint()..color = _tag)
    ..drawPath(body, line(_ink.withValues(alpha: 0.2), 1))
    ..drawCircle(const Offset(12, 16), 3.4, line(_ring, 1.8))
    ..drawPath(
      Path()
        ..moveTo(10.5, 16)
        ..cubicTo(7, 14.5, 4.5, 18, 1.5, 16),
      line(_string, 1.4),
    );
}

Future<void> _write(
  String path,
  int size, {
  required double part,
  bool ground = false,
}) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  final edge = size.toDouble();
  if (ground) {
    canvas.drawRect(Rect.fromLTWH(0, 0, edge, edge), Paint()..color = _page);
  }
  canvas
    ..translate(edge * (1 - part) / 2, edge * (1 - part) / 2)
    ..scale(edge * part / 32);
  _drawTag(canvas);
  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  test('draw the icons', () async {
    await _write('web/favicon.png', 64, part: 1);
    for (final size in const <int>[192, 512]) {
      await _write('web/icons/Icon-$size.png', size, part: 0.76, ground: true);
      await _write(
        'web/icons/Icon-maskable-$size.png',
        size,
        part: 0.6,
        ground: true,
      );
    }
    const folders = <String, int>{
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    const res = 'android/app/src/main/res';
    for (final MapEntry(key: name, value: size) in folders.entries) {
      await _write(
        '$res/mipmap-$name/ic_launcher.png',
        size,
        part: 0.76,
        ground: true,
      );
      // Newer phones cut their own shape out of a larger picture.
      await _write(
        '$res/mipmap-$name/ic_launcher_front.png',
        size * 108 ~/ 48,
        part: 0.5,
      );
    }
  });
}
