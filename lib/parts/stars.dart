import 'package:flutter/material.dart' hide Ink;

import '../l10n/made/texts.dart';
import 'look.dart';

/// 46 is written 4.6, and 50 is written 5.
String starsText(int tenths) =>
    tenths % 10 == 0 ? '${tenths ~/ 10}' : (tenths / 10).toStringAsFixed(1);

class Stars extends StatelessWidget {
  const Stars({super.key, required this.stars});

  final int stars;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    return Semantics(
      label: Texts.of(context).starsOf(stars),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var one = 1; one <= 5; one++)
              Icon(
                one <= stars ? Icons.star : Icons.star_border,
                size: 18,
                color: one <= stars ? ink.stamp : ink.ink2,
              ),
          ],
        ),
      ),
    );
  }
}

class StarInput extends StatelessWidget {
  const StarInput({super.key, required this.stars, required this.onStars});

  final int stars;
  final ValueChanged<int> onStars;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final texts = Texts.of(context);
    return Wrap(
      children: <Widget>[
        for (var one = 1; one <= 5; one++)
          Semantics(
            selected: one == stars,
            child: IconButton(
              tooltip: texts.starsOf(one),
              onPressed: () => onStars(one),
              icon: Icon(
                one <= stars ? Icons.star : Icons.star_border,
                color: one <= stars ? ink.stamp : ink.ink2,
              ),
            ),
          ),
      ],
    );
  }
}
