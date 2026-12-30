import 'package:flutter/material.dart' hide Ink;

import '../l10n/made/texts.dart';
import 'format.dart';
import 'look.dart';
import 'tokens.dart';

class OfflineBar extends StatelessWidget {
  const OfflineBar({super.key, required this.savedAt, this.onRetry});

  final DateTime savedAt;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final texts = Texts.of(context);
    final locale = Localizations.localeOf(context);
    final time = formatMoment(savedAt, locale);

    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: ink.raised,
        border: Border.all(color: ink.line),
        borderRadius: BorderRadius.circular(Sizes.radius),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              texts.offlineFrom(time),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          if (onRetry != null)
            OutlinedButton(onPressed: onRetry, child: Text(texts.tryAgain)),
        ],
      ),
    );
  }
}

class RetryRow extends StatelessWidget {
  const RetryRow({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final texts = Texts.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: ink.card,
        border: Border.all(color: ink.line),
        borderRadius: BorderRadius.circular(Sizes.radius),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: ink.bad),
            ),
          ),
          OutlinedButton(onPressed: onRetry, child: Text(texts.tryAgain)),
        ],
      ),
    );
  }
}
