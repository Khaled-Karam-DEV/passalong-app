import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../l10n/made/texts.dart';
import 'look.dart';
import 'problems.dart';
import 'tokens.dart';

/// For a field with its button right below: when the keyboard of the phone
/// comes, both stay above it, not only the line one writes in.
const EdgeInsets aboveKeyboard = EdgeInsets.fromLTRB(20, 20, 20, 160);

/// The room above a field. Half of its label stands on the edge of the box and
/// reaches up, the further the larger the letters are.
double aboveField(BuildContext context) =>
    12 + MediaQuery.textScalerOf(context).scale(8);

/// A quiet surface with a hairline.
class Sheet extends StatelessWidget {
  const Sheet({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsetsDirectional.all(16),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final radius = BorderRadius.circular(Sizes.radius);
    final box = Container(
      constraints: onTap == null ? null : const BoxConstraints(minHeight: 56),
      padding: padding,
      decoration: BoxDecoration(
        color: ink.card,
        border: Border.all(color: ink.line),
        borderRadius: radius,
      ),
      child: child,
    );
    return onTap == null
        ? box
        : Semantics(
            button: true,
            child: InkWell(onTap: onTap, borderRadius: radius, child: box),
          );
  }
}

class ProblemLine extends StatelessWidget {
  const ProblemLine({super.key, required this.problem});

  final ApiProblem? problem;

  @override
  Widget build(BuildContext context) {
    final shown = problem;
    if (shown == null) {
      return const SizedBox.shrink();
    }
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(top: 8),
        child: Text(
          problemText(shown, Texts.of(context)),
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: Look.of(context).ink.bad),
        ),
      ),
    );
  }
}

/// A round number of what is new. Its meaning is said by whoever shows it.
class CountMark extends StatelessWidget {
  const CountMark({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ink.stamp,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.onPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

Future<bool> askSure(
  BuildContext context, {
  required String question,
  required String yes,
}) async {
  final texts = Texts.of(context);
  final answer = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      content: Text(question),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(texts.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Closes the page of [context] after something that took time. The person may
/// have gone back by then, and the page in front is another one that must stay.
void closePage<T extends Object?>(BuildContext context, [T? result]) {
  if (ModalRoute.of(context)?.isCurrent ?? false) {
    Navigator.of(context).pop<T>(result);
  }
}

Future<T?> openPage<T>(BuildContext context, Widget page) => Navigator.of(
  context,
).push<T>(MaterialPageRoute<T>(builder: (BuildContext context) => page));

void openPageLater(BuildContext context, Widget page) =>
    unawaited(openPage<void>(context, page));

/// An icon with a number on its corner. Both grow together with the letters of
/// the phone, and the number steps aside, so it never hides the icon. A number
/// too wide for that grows less: beside it is the edge of a small screen.
class CountIcon extends StatelessWidget {
  const CountIcon({
    super.key,
    required this.icon,
    required this.count,
    this.spoken,
    this.color,
    this.size = 22,
  });

  final IconData icon;
  final int count;

  /// What a screen reader says for the number. Nothing if the page says it.
  final String? spoken;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    const most = 1.8;
    final grown = (MediaQuery.textScalerOf(context).scale(10) / 10).clamp(
      1.0,
      most,
    );
    final aside = 4 + 10 * (grown - 1);
    final ltr = Directionality.of(context) == TextDirection.ltr;
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 1,
      maxScaleFactor: most,
      child: Badge(
        isLabelVisible: count > 0,
        largeSize: 16 * grown,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        offset: Offset(ltr ? aside : -aside, -4 + 8 * (grown - 1)),
        backgroundColor: Look.of(context).ink.stamp,
        textColor: Theme.of(context).colorScheme.onPrimary,
        label: Semantics(
          label: spoken,
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 28),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(count > 99 ? '99+' : '$count'),
            ),
          ),
        ),
        child: Icon(icon, color: color, size: size * grown),
      ),
    );
  }
}
