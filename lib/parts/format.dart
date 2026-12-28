import 'dart:ui';

import 'package:intl/intl.dart';

/// The same in both languages: "\$120".
/// Between Arabic words a sign would jump behind its number without this mark.
const _leftToRight = '\u200E';

String money(int minor, String currency) => minor < 0
    ? '$_leftToRight${_money(minor, currency)}'
    : _money(minor, currency);

/// Money that came in, with a plus before it.
String gain(int minor, String currency) =>
    '$_leftToRight+${_money(minor, currency)}';

String _money(int minor, String currency) {
  const localeName = 'en';
  final probe = NumberFormat.simpleCurrency(locale: localeName, name: currency);
  final digits = probe.decimalDigits ?? 2;
  final factor = _pow10(digits);
  final isNegative = minor < 0;
  final absolute = minor.abs();
  final major = absolute ~/ factor;
  final fraction = absolute % factor;

  final wholeFormat = NumberFormat.simpleCurrency(
    locale: localeName,
    name: currency,
    decimalDigits: 0,
  );

  if (digits == 0 || fraction == 0) {
    final signedMajor = isNegative ? -major : major;
    return _toWesternDigits(wholeFormat.format(signedMajor));
  }

  final decimalFormat = NumberFormat.decimalPattern(localeName);
  final majorText = _toWesternDigits(decimalFormat.format(major));
  final fracText = fraction.toString().padLeft(digits, '0');
  final sep = _toWesternDigits(decimalFormat.symbols.DECIMAL_SEP);
  // Format 1 or -1 to keep the locale sign and currency symbol placement
  // without ever converting minor units to a floating-point number.
  final template = _toWesternDigits(wholeFormat.format(isNegative ? -1 : 1));
  return template.replaceFirst('1', '$majorText$sep$fracText');
}

int currencyDigits(String currency) {
  final probe = NumberFormat.simpleCurrency(locale: 'en', name: currency);
  return probe.decimalDigits ?? 2;
}

int? parseMoney(String input, String currency) {
  final normalized = _normalizeMoneyInput(input, currency);
  if (normalized.isEmpty) {
    return null;
  }
  if (!RegExp(r'^[0-9.,]+$').hasMatch(normalized)) {
    return null;
  }
  final digits = currencyDigits(currency);
  final dots = '.'.allMatches(normalized).length;
  final commas = ','.allMatches(normalized).length;

  String majorRaw;
  String fracRaw = '';

  if (dots > 0 && commas > 0) {
    final lastDot = normalized.lastIndexOf('.');
    final lastComma = normalized.lastIndexOf(',');
    final sepIndex = lastDot > lastComma ? lastDot : lastComma;
    final thousandChar = lastDot > lastComma ? ',' : '.';
    final left = normalized.substring(0, sepIndex);
    final right = normalized.substring(sepIndex + 1);
    if (left.contains(normalized[sepIndex]) || right.contains(thousandChar)) {
      return null;
    }
    if (!_validThousands(left, thousandChar)) {
      return null;
    }
    majorRaw = left.replaceAll(thousandChar, '');
    fracRaw = right;
  } else if (dots > 1) {
    if (!_validThousands(normalized, '.')) {
      return null;
    }
    majorRaw = normalized.replaceAll('.', '');
  } else if (commas > 1) {
    if (!_validThousands(normalized, ',')) {
      return null;
    }
    majorRaw = normalized.replaceAll(',', '');
  } else if (dots == 1) {
    final parts = normalized.split('.');
    majorRaw = parts[0];
    fracRaw = parts[1];
  } else if (commas == 1) {
    final parts = normalized.split(',');
    final treatAsThousands =
        digits != 3 &&
        parts[0].isNotEmpty &&
        parts[0].length <= 3 &&
        parts[1].length == 3;
    if (treatAsThousands) {
      majorRaw = parts[0] + parts[1];
    } else {
      majorRaw = parts[0];
      fracRaw = parts[1];
    }
  } else {
    majorRaw = normalized;
  }

  if (majorRaw.isEmpty && fracRaw.isEmpty) {
    return null;
  }
  if (digits == 0 && fracRaw.isNotEmpty) {
    return null;
  }
  if (fracRaw.length > digits) {
    return null;
  }
  if (majorRaw.length > 12) {
    return null;
  }

  final major = majorRaw.isEmpty ? 0 : int.tryParse(majorRaw);
  if (major == null) {
    return null;
  }
  if (digits == 0) {
    return major;
  }
  final padded = fracRaw.padRight(digits, '0');
  final frac = int.tryParse(padded);
  if (frac == null) {
    return null;
  }
  return major * _pow10(digits) + frac;
}

String formatMinorForInput(int minor, String currency) {
  final digits = currencyDigits(currency);
  if (digits == 0) {
    return '$minor';
  }
  final factor = _pow10(digits);
  final major = minor ~/ factor;
  final frac = minor % factor;
  if (frac == 0) {
    return '$major';
  }
  return '$major.${frac.toString().padLeft(digits, '0')}';
}

String formatMonthYear(DateTime date, Locale locale) {
  final localeName = _resolveLocale(locale);
  // Owner dates are truncated to the first of the month in UTC.
  final formatted = DateFormat.yMMM(localeName).format(date.toUtc());
  return _toWesternDigits(formatted);
}

/// Words of people keep their own direction, line by line, whatever the
/// language of the page is. Otherwise "12 Main Street" is turned around.
String own(String text) =>
    text.split('\n').map((String line) => '\u2068$line\u2069').join('\n');

/// A clock time today, otherwise the day with it.
String formatMoment(DateTime date, Locale locale, {DateTime? now}) {
  final localeName = _resolveLocale(locale);
  final local = date.toLocal();
  final today = (now ?? DateTime.now()).toLocal();
  final clock = DateFormat.jm(localeName).format(local);
  final sameDay =
      local.year == today.year &&
      local.month == today.month &&
      local.day == today.day;
  if (sameDay) {
    return _toWesternDigits(clock);
  }
  final day = DateFormat.MMMd(localeName).format(local);
  final comma = localeName.startsWith('ar') ? '، ' : ', ';
  return _toWesternDigits('$day$comma$clock');
}

bool _validThousands(String text, String sep) {
  final parts = text.split(sep);
  if (parts.isEmpty || parts[0].isEmpty || parts[0].length > 3) {
    return false;
  }
  for (var i = 1; i < parts.length; i++) {
    if (parts[i].length != 3) {
      return false;
    }
  }
  return true;
}

/// A price copied from the app has its sign, and marks that nobody sees.
String _normalizeMoneyInput(String input, String currency) {
  final bare = _toWesternDigits(input).replaceAll(
    RegExp(r'[\s\u00A0\u061C\u200B-\u200F\u202A-\u202E\u2066-\u2069]'),
    '',
  );
  final sign = NumberFormat.simpleCurrency(
    locale: 'en',
    name: currency,
  ).currencySymbol;
  if (bare.startsWith(sign)) {
    return bare.substring(sign.length);
  }
  return bare.endsWith(sign)
      ? bare.substring(0, bare.length - sign.length)
      : bare;
}

String _resolveLocale(Locale locale) {
  final full = locale.toLanguageTag().replaceAll('-', '_');
  if (NumberFormat.localeExists(full)) {
    return full;
  }
  if (NumberFormat.localeExists(locale.languageCode)) {
    return locale.languageCode;
  }
  return 'en';
}

int _pow10(int exponent) {
  var value = 1;
  for (var i = 0; i < exponent; i++) {
    value *= 10;
  }
  return value;
}

String _toWesternDigits(String input) {
  final buffer = StringBuffer();
  for (final unit in input.codeUnits) {
    if (unit >= 0x0660 && unit <= 0x0669) {
      buffer.writeCharCode(0x0030 + (unit - 0x0660));
    } else if (unit >= 0x06F0 && unit <= 0x06F9) {
      buffer.writeCharCode(0x0030 + (unit - 0x06F0));
    } else if (unit == 0x066B) {
      buffer.write('.');
    } else if (unit == 0x066C) {
      buffer.write(',');
    } else {
      buffer.writeCharCode(unit);
    }
  }
  return buffer.toString();
}
