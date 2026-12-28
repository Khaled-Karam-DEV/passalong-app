/// The one way text from people is cleaned before it is checked and kept.
library;

/// One line. Text with nothing visible in it becomes empty.
String cleanLine(String text) => _clean(text, breaks: false);

/// May have line breaks.
String cleanLines(String text) =>
    _clean(text.replaceAll('\r\n', '\n').replaceAll('\r', '\n'), breaks: true);

// Zero width marks and joiners. They stay inside words, but alone they are nothing.
final RegExp _visible = RegExp(
  r'[^\s\u00AD\u061C\u180E\u200B-\u200F\u2060-\u2064\uFEFF]',
);

String _clean(String text, {required bool breaks}) {
  final out = StringBuffer();
  for (final c in text.runes) {
    final control = c < 0x20 || (c >= 0x7F && c <= 0x9F);
    final half = c >= 0xD800 && c <= 0xDFFF;
    if (c == 0x0A && breaks) {
      out.write('\n');
    } else if (!control && !half && !_turnsText(c)) {
      out.writeCharCode(c);
    }
  }
  final cleaned = out.toString();
  return _visible.hasMatch(cleaned) ? cleaned.trim() : '';
}

// These make later text read backwards. U+200E and U+200F stay, Arabic uses them.
bool _turnsText(int c) =>
    (c >= 0x202A && c <= 0x202E) || (c >= 0x2066 && c <= 0x2069);

const Map<String, String> _sameLetter = {
  'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ٱ': 'ا', //
  'ى': 'ي', 'ة': 'ه', 'ؤ': 'و', 'ئ': 'ي',
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'æ': 'ae',
  'ç': 'c', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'œ': 'oe',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', 'ÿ': 'y', 'ß': 'ss',
};

final RegExp _marks = RegExp('[\u064B-\u065F\u0670\u0640]');
final RegExp _word = RegExp(r'[\p{L}\p{Nd}]+', unicode: true);

/// Text as search sees it: small letters, no accents, one shape for each
/// Arabic letter.
String plain(String text) => text
    .toLowerCase()
    .replaceAll(_marks, '')
    .split('')
    .map((letter) => _sameLetter[letter] ?? letter)
    .join()
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

List<String> wordsOf(String plainText) =>
    _word.allMatches(plainText).map((match) => match[0]!).toList();

/// How well the words of [wanted] are found in [words], from 0 to 1. Each word
/// is compared in pieces of three letters, so "lether" finds "leather".
double likeness(String wanted, List<String> words) {
  final asked = wordsOf(wanted);
  if (asked.isEmpty || words.isEmpty) {
    return 0;
  }
  var sum = 0.0;
  for (final one in asked) {
    final pieces = _pieces(one);
    final best = words
        .map((word) => _pieces(word).intersection(pieces).length)
        .reduce((a, b) => a > b ? a : b);
    sum += best / pieces.length;
  }
  return sum / asked.length;
}

Set<String> _pieces(String word) {
  final padded = '  $word ';
  return {
    for (var i = 0; i + 3 <= padded.length; i++) padded.substring(i, i + 3),
  };
}
