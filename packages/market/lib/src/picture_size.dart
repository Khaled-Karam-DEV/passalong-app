import 'dart:typed_data';

typedef PictureSize = ({int width, int height, String type});

/// Reads how large a picture is, or null when it is not a JPEG, PNG or WebP.
/// Only the head of the file is read. A turned phone photo counts as it is seen.
PictureSize? pictureSize(Uint8List bytes) {
  try {
    final size = _jpeg(bytes) ?? _png(bytes) ?? _webp(bytes);
    return size == null || size.width < 1 || size.height < 1 ? null : size;
  } on RangeError {
    return null;
  }
}

PictureSize? _jpeg(Uint8List b) {
  if (b[0] != 0xFF || b[1] != 0xD8) {
    return null;
  }
  final data = ByteData.sublistView(b);
  var turned = false;
  var at = 2;
  while (true) {
    if (b[at] != 0xFF) {
      return null;
    }
    final marker = b[at + 1];
    if (marker == 0xFF) {
      at++;
      continue;
    }
    final isSize =
        marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isSize) {
      final height = data.getUint16(at + 5);
      final width = data.getUint16(at + 7);
      return turned
          ? (width: height, height: width, type: 'jpeg')
          : (width: width, height: height, type: 'jpeg');
    }
    if (marker == 0xD9 || marker == 0xDA) {
      return null;
    }
    final length = data.getUint16(at + 2);
    if (length < 2) {
      return null;
    }
    if (marker == 0xE1 && _starts(b, at + 4, 'Exif')) {
      turned = _isTurned(data, at + 10, at + 2 + length);
    }
    at += 2 + length;
  }
}

/// The orientation of the EXIF part: 5 to 8 swap width and height.
bool _isTurned(ByteData data, int start, int end) {
  try {
    final order = data.getUint16(start) == 0x4949 ? Endian.little : Endian.big;
    final list = start + data.getUint32(start + 4, order);
    final count = data.getUint16(list, order);
    for (var i = 0; i < count; i++) {
      final entry = list + 2 + i * 12;
      if (entry + 12 > end) {
        return false;
      }
      if (data.getUint16(entry, order) == 0x0112) {
        final way = data.getUint16(entry + 8, order);
        return way >= 5 && way <= 8;
      }
    }
  } on RangeError {
    // A broken EXIF part does not make the picture bad.
  }
  return false;
}

PictureSize? _png(Uint8List b) {
  if (b[0] != 0x89 || !_starts(b, 1, 'PNG') || !_starts(b, 12, 'IHDR')) {
    return null;
  }
  final data = ByteData.sublistView(b);
  return (width: data.getUint32(16), height: data.getUint32(20), type: 'png');
}

PictureSize? _webp(Uint8List b) {
  if (!_starts(b, 0, 'RIFF') || !_starts(b, 8, 'WEBP')) {
    return null;
  }
  final data = ByteData.sublistView(b);
  if (_starts(b, 12, 'VP8X')) {
    int three(int at) => b[at] | b[at + 1] << 8 | b[at + 2] << 16;
    return (width: three(24) + 1, height: three(27) + 1, type: 'webp');
  }
  if (_starts(b, 12, 'VP8L')) {
    final bits = data.getUint32(21, Endian.little);
    return (
      width: (bits & 0x3FFF) + 1,
      height: ((bits >> 14) & 0x3FFF) + 1,
      type: 'webp',
    );
  }
  if (_starts(b, 12, 'VP8 ')) {
    return (
      width: data.getUint16(26, Endian.little) & 0x3FFF,
      height: data.getUint16(28, Endian.little) & 0x3FFF,
      type: 'webp',
    );
  }
  return null;
}

bool _starts(Uint8List b, int at, String text) {
  for (var i = 0; i < text.length; i++) {
    if (b[at + i] != text.codeUnitAt(i)) {
      return false;
    }
  }
  return true;
}
