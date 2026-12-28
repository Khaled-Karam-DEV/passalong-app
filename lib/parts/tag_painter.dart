import 'package:flutter/rendering.dart';

import 'tokens.dart';

enum TagSize { small, large }

class StrikePainter extends CustomPainter {
  const StrikePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(-2, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height * 0.38,
        size.width + 2,
        size.height * 0.28,
      );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant StrikePainter oldDelegate) =>
      oldDelegate.color != color;
}

class TagPainter extends CustomPainter {
  const TagPainter({
    required this.ink,
    required this.tagSize,
    required this.textDirection,
  });

  final Ink ink;
  final TagSize tagSize;
  final TextDirection textDirection;

  double get _stringLead => tagSize == TagSize.large ? 22 : 14;
  double get _chamfer => tagSize == TagSize.large ? 16 : 10;
  double get _holeOffset => tagSize == TagSize.large ? 17 : 11;
  double get _holeRadius => tagSize == TagSize.large ? 5.0 : 3.5;
  double get _ringStroke => tagSize == TagSize.large ? 3.0 : 2.0;
  double get _stringStroke => tagSize == TagSize.large ? 2.0 : 1.5;

  Offset holeCenterFor(Size size) {
    final leftX = _stringLead + _holeOffset;
    final x = textDirection == TextDirection.rtl ? size.width - leftX : leftX;
    return Offset(x, size.height / 2);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= _stringLead + 4 || size.height <= 4) {
      return;
    }

    canvas.save();
    if (textDirection == TextDirection.rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }

    final x0 = _stringLead;
    final w = size.width;
    final h = size.height;
    final r = Sizes.radius.clamp(0.0, h / 4);
    final c = _chamfer.clamp(0.0, h * 0.36);

    final body = Path()
      ..moveTo(x0 + c, 0)
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(x0 + c, h)
      ..lineTo(x0, h - c)
      ..lineTo(x0, c)
      ..close();

    final holeCenter = Offset(x0 + _holeOffset, h / 2);
    final hole = Path()
      ..addOval(Rect.fromCircle(center: holeCenter, radius: _holeRadius));

    final punched = Path.combine(PathOperation.difference, body, hole);
    canvas.drawPath(
      punched,
      Paint()
        ..color = ink.tag
        ..style = PaintingStyle.fill,
    );

    canvas.drawPath(
      body,
      Paint()
        ..color = ink.line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    canvas.drawCircle(
      holeCenter,
      _holeRadius + _ringStroke / 2,
      Paint()
        ..color = ink.ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = _ringStroke,
    );

    final stringPaint = Paint()
      ..color = ink.ink3
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stringStroke
      ..strokeCap = StrokeCap.round;

    final loopPath = Path()
      ..moveTo(holeCenter.dx - _holeRadius * 0.3, holeCenter.dy - _holeRadius)
      ..cubicTo(
        x0 + _holeOffset * 0.25,
        holeCenter.dy - _holeRadius * 2.1,
        x0 - _stringLead * 0.1,
        holeCenter.dy + _holeRadius * 1.9,
        holeCenter.dx - _holeRadius * 0.2,
        holeCenter.dy + _holeRadius * 0.8,
      );
    canvas.drawPath(loopPath, stringPaint);

    final stringPath = Path()
      ..moveTo(holeCenter.dx - _holeRadius * 0.5, holeCenter.dy)
      ..cubicTo(
        x0 - _stringLead * 0.15,
        holeCenter.dy + h * 0.22,
        _stringLead * 0.45,
        h * 0.12,
        1.5,
        h * 0.38,
      );
    canvas.drawPath(stringPath, stringPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant TagPainter oldDelegate) {
    return oldDelegate.tagSize != tagSize ||
        oldDelegate.textDirection != textDirection ||
        oldDelegate.ink.tag != ink.tag ||
        oldDelegate.ink.ring != ink.ring ||
        oldDelegate.ink.line != ink.line ||
        oldDelegate.ink.ink3 != ink.ink3;
  }
}
