import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../data/shop.dart';
import 'look.dart';
import 'shop_picture.dart';
import 'tokens.dart';

class ItemPhoto extends StatelessWidget {
  const ItemPhoto({
    super.key,
    required this.shop,
    required this.photo,
    this.width = 800,
    this.fit = BoxFit.cover,
    this.semanticLabel,
  });

  final Shop shop;
  final Photo? photo;
  final int width;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final target = photo;
    if (target == null) {
      return _labeled(_Placeholder(ink: ink));
    }
    return Image(
      image: shopPicture(
        shop.api,
        shop.photoUrl(target.id, width),
        width: width,
      ),
      fit: fit,
      semanticLabel: semanticLabel,
      errorBuilder:
          (BuildContext context, Object error, StackTrace? stackTrace) {
            return _labeled(_Placeholder(ink: ink));
          },
      loadingBuilder:
          (BuildContext context, Widget child, ImageChunkEvent? progress) {
            if (progress == null) {
              return child;
            }
            return _Placeholder(ink: ink);
          },
    );
  }

  Widget _labeled(Widget child) {
    final label = semanticLabel;
    if (label == null || label.isEmpty) {
      return child;
    }
    return Semantics(
      image: true,
      label: label,
      excludeSemantics: true,
      child: child,
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.ink});

  final Ink ink;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: ink.raised,
      child: Center(
        child: Icon(Icons.photo_outlined, size: 28, color: ink.ink2),
      ),
    );
  }
}
