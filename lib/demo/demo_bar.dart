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
    final scope = DemoScope.of(context);
    if (scope == null) {
      return const SizedBox.shrink();
    }
    final market = scope.demo.market;
    final texts = Texts.of(context);
    final ink = Look.of(context).ink;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ink.raised,
        border: Border(bottom: BorderSide(color: ink.line)),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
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
            if (market.wasDamaged) _Bad(texts.demoWasDamaged),
            StreamBuilder<bool>(
              stream: market.savesChanges,
              initialData: market.saves,
              builder: (BuildContext context, AsyncSnapshot<bool> saves) =>
                  saves.data ?? true
                  ? const SizedBox.shrink()
                  : _Bad(texts.demoNotSaved),
            ),
          ],
        ),
      ),
    );
  }
}

/// Something about the demo that one should know, also with a screen reader.
class _Bad extends StatelessWidget {
  const _Bad(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 12, bottom: 12),
    child: Semantics(
      liveRegion: true,
      child: Text(
        words,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Look.of(context).ink.bad),
      ),
    ),
  );
}
