import 'dart:math' as math;

import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../l10n/made/texts.dart';
import 'format.dart';
import 'look.dart';
import 'tokens.dart';

class OwnerStamp extends StatelessWidget {
  const OwnerStamp({
    super.key,
    required this.owner,
    this.index = 0,
    this.onManila = false,
    this.diameter = 72,
  });

  final Owner owner;
  final int index;
  final bool onManila;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final locale = Localizations.localeOf(context);
    final texts = Localizations.of<Texts>(context, Texts);
    // Blue ink on manila paper always uses the dark ink-pad blue so it stays
    // legible on tan cardstock in both light and dark themes.
    final color = onManila ? Ink.light.stamp : look.ink.stamp;
    final displayName = owner.name.trim().isEmpty
        ? (texts?.tagSomebody ?? 'Somebody')
        : owner.name.trim();
    final dateText = formatMonthYear(owner.since, locale);
    final tilt = _tiltFor(index);

    return Semantics(
      label: '$displayName, $dateText',
      excludeSemantics: true,
      child: Transform.rotate(
        angle: tilt,
        child: SizedBox(
          width: diameter,
          height: diameter,
          child: CustomPaint(
            painter: _DoubleRingPainter(color: color),
            child: Padding(
              // The date is low in its line, so there is more room below.
              padding: EdgeInsetsDirectional.fromSTEB(
                _besideText,
                _besideText - 1,
                _besideText,
                _besideText + 1,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      displayName.toUpperCase(),
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'Plex',
                        fontSize: Sizes.textXs,
                        fontWeight: FontWeight.w600,
                        letterSpacing: spreadOf(displayName, 0.6),
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateText,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'Plex',
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Letters have corners and the ring is round. So the words get the square
  /// that fits into the inner ring, and none stands on it.
  double get _besideText =>
      diameter / 2 - (diameter / 2 - _innerRing) * _squareInRing;

  static const double _squareInRing = 0.72;

  static double _tiltFor(int index) {
    const angles = <double>[-0.09, 0.07, -0.05, 0.1];
    return angles[index % angles.length];
  }
}

/// How far the two rings are from the edge.
const double _outerRing = 1.5;
const double _innerRing = 5.5;

class _DoubleRingPainter extends CustomPainter {
  const _DoubleRingPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    final outerRadius = radius - _outerRing;
    final innerRadius = radius - _innerRing;

    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(
      center,
      innerRadius,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
  }

  @override
  bool shouldRepaint(covariant _DoubleRingPainter oldDelegate) =>
      oldDelegate.color != color;
}

class WordStamp extends StatelessWidget {
  const WordStamp({super.key, required this.text, this.isSold = false});

  final String text;
  final bool isSold;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final stampColor = isSold ? ink.bad : ink.stamp;

    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Transform.rotate(
        angle: -0.14,
        child: Container(
          padding: const EdgeInsetsDirectional.all(3),
          decoration: BoxDecoration(
            color: ink.card,
            border: Border.all(color: stampColor, width: 2),
            borderRadius: BorderRadius.circular(Sizes.radius),
          ),
          child: Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              border: Border.all(color: stampColor),
              borderRadius: BorderRadius.circular(2),
            ),
            child: Text(
              text.toUpperCase(),
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontFamily: 'Plex',
                fontSize: Sizes.textLg,
                fontWeight: FontWeight.w600,
                letterSpacing: spreadOf(text, 1.4),
                color: stampColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final RegExp _arabic = RegExp('[\u0600-\u06FF]');

/// Letters on a stamp stand apart. Arabic letters are joined, so not those.
double spreadOf(String text, double spread) =>
    _arabic.hasMatch(text) ? 0 : spread;

/// The newest stamp comes down after the tag has swung.
class StampDown extends StatelessWidget {
  const StampDown({super.key, required this.child, this.still = false});

  final Widget child;
  final bool still;

  @override
  Widget build(BuildContext context) {
    if (still || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 780),
      curve: const Interval(600 / 780, 1, curve: Curves.easeIn),
      child: child,
      builder: (BuildContext context, double down, Widget? child) => Opacity(
        opacity: down,
        child: Transform.scale(scale: 1.4 - 0.4 * down, child: child),
      ),
    );
  }
}
