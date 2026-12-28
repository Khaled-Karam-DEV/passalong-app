import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Ids that nobody can guess without the seed, and that come out the same when
/// the same story is played again from the same seed.
class Ids {
  Ids(this._seed);

  final String _seed;
  int _count = 0;

  String next() {
    final bytes = sha256.convert(utf8.encode('$_seed/${_count++}')).bytes;
    final hex = [
      for (var i = 0; i < 16; i++)
        (switch (i) {
          6 => (bytes[i] & 0x0F) | 0x40,
          8 => (bytes[i] & 0x3F) | 0x80,
          _ => bytes[i],
        }).toRadixString(16).padLeft(2, '0'),
    ].join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
