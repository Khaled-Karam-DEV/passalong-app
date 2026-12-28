import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../data/api.dart';

/// A picture of the shop: over the net, or from inside the app in the demo.
ImageProvider<Object> shopPicture(
  Api api,
  String url, {
  required int width,
  Map<String, String>? headers,
}) => api.isInside
    ? ResizeImage(
        _InsidePicture(api, url),
        width: width,
        policy: ResizeImagePolicy.fit,
      )
    : NetworkImage(url, headers: headers);

@immutable
class _InsidePicture extends ImageProvider<_InsidePicture> {
  const _InsidePicture(this.api, this.url);

  final Api api;
  final String url;

  @override
  Future<_InsidePicture> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_InsidePicture>(this);

  @override
  ImageStreamCompleter loadImage(
    _InsidePicture key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _load(key, decode),
    scale: 1,
    debugLabel: key.url,
  );

  static Future<ui.Codec> _load(
    _InsidePicture key,
    ImageDecoderCallback decode,
  ) async {
    final bytes = await key.api.picture(key.url);
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) =>
      other is _InsidePicture && other.api == api && other.url == url;

  @override
  int get hashCode => Object.hash(api, url);
}
