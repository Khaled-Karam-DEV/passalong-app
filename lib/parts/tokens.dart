// Generated from design/tokens.json by scripts/generate.mjs. Do not edit.
import 'package:flutter/painting.dart';

class Ink {
  const Ink({
    required this.page,
    required this.card,
    required this.raised,
    required this.line,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.stamp,
    required this.tag,
    required this.tagInk,
    required this.ring,
    required this.good,
    required this.bad,
  });

  final Color page;
  final Color card;
  final Color raised;
  final Color line;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color stamp;
  final Color tag;
  final Color tagInk;
  final Color ring;
  final Color good;
  final Color bad;

  static const light = Ink(
    page: Color(0xFFF7F8F7),
    card: Color(0xFFFFFFFF),
    raised: Color(0xFFEEF0EE),
    line: Color(0x1A161A18),
    ink: Color(0xFF161A18),
    ink2: Color(0xFF4B534F),
    ink3: Color(0xFF68706C),
    stamp: Color(0xFF2440B8),
    tag: Color(0xFFF0D189),
    tagInk: Color(0xFF2A2413),
    ring: Color(0xFFB4232C),
    good: Color(0xFF1C7A46),
    bad: Color(0xFFB4232C),
  );

  static const dark = Ink(
    page: Color(0xFF141615),
    card: Color(0xFF1B1E1C),
    raised: Color(0xFF262A28),
    line: Color(0x1AECEFED),
    ink: Color(0xFFECEFED),
    ink2: Color(0xFFA6AEAA),
    ink3: Color(0xFF8A928E),
    stamp: Color(0xFF93A5FF),
    tag: Color(0xFFE3C27A),
    tagInk: Color(0xFF2A2413),
    ring: Color(0xFFB4232C),
    good: Color(0xFF58C28A),
    bad: Color(0xFFF0787F),
  );
}

abstract final class Sizes {
  static const double textXs = 13;
  static const double textSm = 15;
  static const double textBase = 17;
  static const double textLg = 20;
  static const double textXl = 26;
  static const double textXl2 = 34;
  static const double textXl3 = 48;
  static const double radius = 4;
}
