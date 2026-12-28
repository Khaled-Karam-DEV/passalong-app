import 'dart:async';

import 'package:flutter/material.dart';

import '../data/choices.dart';
import '../data/language_switch.dart';
import '../data/session.dart';
import '../l10n/made/texts.dart';

/// Language and light or dark, on top of the first page.
class TopChoices extends StatefulWidget {
  const TopChoices({super.key, required this.session, required this.choices});

  final Session session;
  final Choices choices;

  @override
  State<TopChoices> createState() => _TopChoicesState();
}

class _TopChoicesState extends State<TopChoices> {
  late final LanguageSwitch _language = LanguageSwitch(
    session: widget.session,
    choices: widget.choices,
  );

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final dark = Theme.of(context).brightness == Brightness.dark;
    final next = Locale(arabic ? 'en' : 'ar');
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        TextButton(
          onPressed: () => unawaited(_language.to(next)),
          child: Text(
            arabic ? texts.languageEnglish : texts.languageArabic,
            locale: next,
          ),
        ),
        IconButton(
          tooltip:
              '${texts.themeHeading}: '
              '${dark ? texts.themeLight : texts.themeDark}',
          onPressed: () => unawaited(
            widget.choices.toggleTheme(Theme.of(context).brightness),
          ),
          icon: Icon(
            dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          ),
        ),
      ],
    );
  }
}
