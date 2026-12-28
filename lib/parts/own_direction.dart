import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show Bidi;

/// For a field where a person writes sentences. English words run from left to
/// right on an Arabic page too, otherwise their full stop jumps to the front.
/// The text still stands at the side where the page begins.
class OwnDirection extends StatelessWidget {
  const OwnDirection({
    super.key,
    required this.controller,
    required this.builder,
  });

  final TextEditingController controller;
  final Widget Function(TextDirection direction, TextAlign align) builder;

  @override
  Widget build(BuildContext context) {
    final page = Directionality.of(context);
    final align = page == TextDirection.rtl ? TextAlign.right : TextAlign.left;
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? child) =>
          builder(_directionOf(controller.text) ?? page, align),
    );
  }

  /// The first letter decides, as in every other text. Null without letters.
  static TextDirection? _directionOf(String text) => Bidi.startsWithRtl(text)
      ? TextDirection.rtl
      : Bidi.startsWithLtr(text)
      ? TextDirection.ltr
      : null;
}
