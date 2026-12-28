import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/draft_controller.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import 'look.dart';
import 'problems.dart';
import 'tokens.dart';

class SaveStatusBar extends StatelessWidget {
  const SaveStatusBar({
    super.key,
    required this.status,
    required this.onReloadVersion,
    this.problem,
  });

  final SaveStatus status;
  final VoidCallback onReloadVersion;
  final ApiProblem? problem;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    if (status == SaveStatus.idle) {
      return const SizedBox.shrink();
    }

    final child = switch (status) {
      SaveStatus.idle => const SizedBox.shrink(),
      SaveStatus.saving => Text(texts.saving, style: theme.textTheme.bodySmall),
      SaveStatus.saved => Text(
        texts.saved,
        style: theme.textTheme.bodySmall?.copyWith(color: ink.good),
      ),
      SaveStatus.retrying => Text(
        texts.notSavedRetrying,
        style: theme.textTheme.bodySmall?.copyWith(color: ink.bad),
      ),
      SaveStatus.failed => Text(
        problem == null ? texts.problemGeneric : problemText(problem!, texts),
        style: theme.textTheme.bodySmall?.copyWith(color: ink.bad),
      ),
      SaveStatus.conflict => Container(
        padding: const EdgeInsetsDirectional.all(10),
        decoration: BoxDecoration(
          color: ink.raised,
          border: Border.all(color: ink.bad),
          borderRadius: BorderRadius.circular(Sizes.radius),
        ),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              texts.versionOldNotice,
              style: theme.textTheme.bodySmall?.copyWith(color: ink.bad),
            ),
            OutlinedButton(
              onPressed: onReloadVersion,
              child: Text(texts.loadLatest),
            ),
          ],
        ),
      ),
    };
    return Semantics(liveRegion: true, child: child);
  }
}

class CategoryPickerRow extends StatelessWidget {
  const CategoryPickerRow({
    super.key,
    required this.label,
    required this.value,
    required this.hasValue,
    required this.onTap,
    this.errorText,
  });

  final String label;
  final String value;
  final bool hasValue;
  final VoidCallback onTap;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(label, style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        Semantics(
          button: true,
          label: '$label: $value',
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(Sizes.radius),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              decoration: BoxDecoration(
                color: ink.card,
                border: Border.all(
                  color: errorText != null ? ink.bad : ink.line,
                ),
                borderRadius: BorderRadius.circular(Sizes.radius),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      value,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: hasValue ? ink.ink : ink.ink2,
                      ),
                    ),
                  ),
                  Icon(
                    Directionality.of(context) == TextDirection.rtl
                        ? Icons.chevron_left
                        : Icons.chevron_right,
                    color: ink.ink2,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (errorText != null) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: theme.textTheme.bodySmall?.copyWith(color: ink.bad),
          ),
        ],
      ],
    );
  }
}

Future<String?> showCategoryPicker(
  BuildContext context,
  List<Category> categories,
) {
  final locale = Localizations.localeOf(context);
  final texts = Texts.of(context);
  return showModalBottomSheet<String>(
    context: context,
    builder: (BuildContext context) {
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.all(16),
              child: Text(
                texts.chooseCategory,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final cat in categories)
              ListTile(
                title: Text(cat.names.forLocale(locale)),
                onTap: () => Navigator.of(context).pop(cat.slug),
              ),
          ],
        ),
      );
    },
  );
}

class SignInToPutUp extends StatelessWidget {
  const SignInToPutUp({super.key, required this.isTab, required this.onSignIn});

  final bool isTab;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final content = SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(texts.putUpHeading, style: theme.textTheme.headlineMedium),
          const SizedBox(height: 12),
          Text(texts.signInToPutUp, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 16),
          FilledButton(onPressed: onSignIn, child: Text(texts.signIn)),
        ],
      ),
    );
    if (isTab) {
      return content;
    }
    return Scaffold(
      appBar: AppBar(title: Text(texts.putUpHeading)),
      body: SafeArea(child: content),
    );
  }
}
