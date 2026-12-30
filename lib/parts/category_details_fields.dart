import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../l10n/made/texts.dart';
import 'choice_box.dart';
import 'look.dart';
import 'tokens.dart';
import 'problems.dart';
import 'small.dart';

class CategoryDetailsFields extends StatelessWidget {
  const CategoryDetailsFields({
    super.key,
    required this.category,
    required this.values,
    required this.fieldErrors,
    required this.onChanged,
  });

  final Category category;
  final Map<String, String> values;
  final Map<String, String> fieldErrors;
  final void Function(String key, String value) onChanged;

  @override
  Widget build(BuildContext context) {
    if (category.details.isEmpty) {
      return const SizedBox.shrink();
    }
    final texts = Texts.of(context);
    final locale = Localizations.localeOf(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final detail in category.details) ...<Widget>[
          SizedBox(height: aboveField(context)),
          _buildDetailField(context, detail, texts, locale, theme, ink),
        ],
      ],
    );
  }

  Widget _buildDetailField(
    BuildContext context,
    CategoryDetail detail,
    Texts texts,
    Locale locale,
    ThemeData theme,
    Ink ink,
  ) {
    final label = detail.names.forLocale(locale);
    final current = values[detail.key] ?? '';
    final errCode =
        fieldErrors['details.${detail.key}'] ?? fieldErrors[detail.key];
    final error = fieldErrorText(errCode, texts);

    if (detail.kind == DetailKind.choice && detail.choices.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(label, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final choice in detail.choices)
                ChoiceBox(
                  label: choice.names.forLocale(locale),
                  selected: current == choice.key,
                  onTap: () => onChanged(
                    detail.key,
                    current == choice.key ? '' : choice.key,
                  ),
                ),
            ],
          ),
          if (error != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              error,
              style: theme.textTheme.bodySmall?.copyWith(color: ink.bad),
            ),
          ],
        ],
      );
    }

    return TextFormField(
      key: ValueKey<String>('${category.slug}.${detail.key}'),
      initialValue: current,
      keyboardType: detail.kind == DetailKind.number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      maxLength: 100,
      decoration: InputDecoration(
        labelText: label,
        errorText: error,
        counterText: '',
      ),
      onChanged: (String value) => onChanged(detail.key, value),
    );
  }
}
