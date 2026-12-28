import 'package:flutter/material.dart' hide Ink;

import 'look.dart';

/// The app is made for a phone. In a wide window it stays as wide as one can
/// read well, in the middle.
class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.child});

  static const double widest = 560;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.width <= widest + 80) {
      return child;
    }
    final ink = Look.of(context).ink;
    return ColoredBox(
      color: ink.raised,
      child: Center(
        child: Container(
          width: widest,
          foregroundDecoration: BoxDecoration(
            border: Border.symmetric(vertical: BorderSide(color: ink.line)),
          ),
          child: MediaQuery(
            data: media.copyWith(size: Size(widest, media.size.height)),
            child: child,
          ),
        ),
      ),
    );
  }
}
