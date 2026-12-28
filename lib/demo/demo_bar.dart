import 'package:flutter/material.dart' hide Ink;

import '../l10n/made/texts.dart';
import '../parts/look.dart';
import '../parts/small.dart';
import 'demo_page.dart';
import 'demo_scope.dart';

/// Says on every tab that this is a demo, and opens its page.
class DemoBar extends StatelessWidget {
  const DemoBar({super.key});

  @override
  Widget build(BuildContext context) {
    if (DemoScope.of(context) == null) {
      return const SizedBox.shrink();
    }
    final texts = Texts.of(context);
    final ink = Look.of(context).ink;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ink.raised,
        border: Border(bottom: BorderSide(color: ink.line)),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                texts.demoBar,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            TextButton(
              onPressed: () => openPageLater(context, const DemoPage()),
              child: Text(texts.demoOpen),
            ),
          ],
        ),
      ),
    );
  }
}
