import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:passalong/parts/format.dart';

void main() {
  final arabicIndic = RegExp(r'[\u0660-\u0669\u06F0-\u06F9]');

  test('a moment is a clock time today and has its day otherwise', () async {
    await initializeDateFormatting();
    final now = DateTime(2026, 1, 20, 22);
    final today = DateTime(2026, 1, 20, 9, 5);
    final before = DateTime(2026, 1, 18, 21, 30);
    String text(DateTime at, String language) =>
        formatMoment(at, Locale(language), now: now);
    expect(text(today, 'en'), contains('9:05'));
    expect(text(today, 'en'), isNot(contains('Jan')));
    expect(text(before, 'en'), startsWith('Jan 18, 9:30'));
    expect(text(before, 'ar'), contains('9:30'));
    expect(text(before, 'ar'), isNot(contains(arabicIndic)));
  });

  test('words of people keep their own direction in every line', () {
    expect(
      own('12 Main Street\nCairo'),
      '\u206812 Main Street\u2069\n\u2068Cairo\u2069',
    );
  });

  test('formatMonthYear displays UTC month boundaries in UTC', () async {
    await initializeDateFormatting();
    final aprStart = DateTime.utc(2025, 4, 1);
    final marEnd = DateTime.utc(2025, 3, 31, 23, 59);
    expect(formatMonthYear(aprStart, const Locale('en')), 'Apr 2025');
    expect(formatMonthYear(aprStart.toLocal(), const Locale('en')), 'Apr 2025');
    expect(formatMonthYear(marEnd, const Locale('en')), 'Mar 2025');
    final arabic = formatMonthYear(aprStart, const Locale('ar'));
    expect(arabic, contains('2025'));
    expect(arabic, isNot(contains(arabicIndic)));
  });

  group('money formatting', () {
    test('formats whole major amounts without trailing zeros', () {
      expect(money(4000, 'USD'), r'$40');
      expect(money(0, 'USD'), r'$0');
      expect(money(123400, 'USD'), r'$1,234');
    });

    test('formats fractional and negative minor units', () {
      expect(money(4050, 'USD'), r'$40.50');
      expect(money(123456, 'USD'), r'$1,234.56');
      expect(money(-50, 'USD'), '\u200E-\$0.50');
      expect(money(-4000, 'USD'), '\u200E-\$40');
    });

    test('handles zero-decimal and three-decimal currencies', () {
      expect(money(500, 'JPY'), '¥500');
      expect(money(1500, 'KWD'), contains('1.500'));
    });
  });

  group('parseMoney', () {
    test('parses dot, comma, whole numbers, and Arabic digits as text', () {
      expect(parseMoney('12.5', 'USD'), 1250);
      expect(parseMoney('12,50', 'USD'), 1250);
      expect(parseMoney('12', 'USD'), 1200);
      expect(parseMoney('0', 'USD'), 0);
      expect(parseMoney('١٢٫٥٠', 'USD'), 1250);
      expect(parseMoney('١٢.٥', 'USD'), 1250);
      expect(parseMoney('١٢,٥', 'USD'), 1250);
      expect(parseMoney('1,200.50', 'USD'), 120050);
      expect(parseMoney('1.200,50', 'USD'), 120050);
      expect(parseMoney('1,200', 'USD'), 120000);
      expect(parseMoney('500', 'JPY'), 500);
      expect(parseMoney('1.250', 'KWD'), 1250);
    });

    test('rejects invalid or overly precise money text', () {
      expect(parseMoney('', 'USD'), isNull);
      expect(parseMoney('-12', 'USD'), isNull);
      expect(parseMoney('abc', 'USD'), isNull);
      expect(parseMoney('12.345', 'USD'), isNull);
      expect(parseMoney('12.5', 'JPY'), isNull);
      expect(parseMoney('1,2,3', 'USD'), isNull);
    });
  });
}
