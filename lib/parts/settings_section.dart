import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/choices.dart';
import '../data/models.dart';
import '../data/session.dart';
import '../l10n/made/texts.dart';
import 'choice_box.dart';
import 'look.dart';
import 'problems.dart';

class SettingsSection extends StatefulWidget {
  const SettingsSection({
    super.key,
    required this.session,
    required this.choices,
  });

  final Session session;
  final Choices choices;

  @override
  State<SettingsSection> createState() => _SettingsSectionState();
}

class _SettingsSectionState extends State<SettingsSection> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _town = TextEditingController();
  String? _syncedMemberId;
  bool _saving = false;
  bool _savedNotice = false;
  ApiProblem? _error;
  Language? _wanted;
  bool _telling = false;

  @override
  void initState() {
    super.initState();
    _syncFromMember();
  }

  @override
  void didUpdateWidget(covariant SettingsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncFromMember();
  }

  void _syncFromMember() {
    final member = widget.session.member;
    if (member != null && member.id != _syncedMemberId) {
      _syncedMemberId = member.id;
      _name.text = member.name;
      _town.text = member.town;
      _savedNotice = false;
      _error = null;
      _wanted = null;
    } else if (member == null) {
      _syncedMemberId = null;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _town.dispose();
    super.dispose();
  }

  Future<void> _saveProfile(Locale locale) async {
    if (_saving || !widget.session.isSignedIn) {
      return;
    }
    setState(() {
      _saving = true;
      _savedNotice = false;
      _error = null;
    });
    final language = locale.languageCode == 'ar' ? Language.ar : Language.en;
    try {
      await widget.session.changeMe(
        name: _name.text.trim(),
        town: _town.text.trim(),
        language: language,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _savedNotice = true;
      });
    } on ApiProblem catch (problem) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _error = problem;
      });
    }
  }

  /// One request at a time, so that the last choice is the one that stays.
  Future<void> _setLanguage(Locale next) async {
    _wanted = next.languageCode == 'ar' ? Language.ar : Language.en;
    await widget.choices.setLocale(next);
    if (_telling) {
      return;
    }
    _telling = true;
    try {
      while (true) {
        final member = widget.session.member;
        final wanted = _wanted;
        if (member == null || wanted == null || member.language == wanted) {
          return;
        }
        await widget.session.changeMe(
          name: member.name,
          town: member.town,
          language: wanted,
        );
        if (widget.session.member?.language != wanted) {
          return;
        }
      }
    } on Object {
      // Local language is already switched.
    } finally {
      _telling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncFromMember();
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final locale = Localizations.localeOf(context);
    final member = widget.session.member;
    final fields = _error?.fields ?? const <String, String>{};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(texts.settingsHeading, style: theme.textTheme.titleLarge),
        if (member != null) ...<Widget>[
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            decoration: InputDecoration(
              labelText: texts.fieldName,
              errorText: fieldErrorText(fields['name'], texts),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _town,
            decoration: InputDecoration(
              labelText: texts.fieldTown,
              errorText: fieldErrorText(fields['town'], texts),
            ),
          ),
          if (_error != null && fields.isEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              problemText(_error!, texts),
              style: theme.textTheme.bodySmall?.copyWith(color: ink.bad),
            ),
          ],
          if (_savedNotice) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              texts.saved,
              style: theme.textTheme.bodySmall?.copyWith(color: ink.good),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              onPressed: _saving ? null : () => unawaited(_saveProfile(locale)),
              child: Text(texts.saveProfile),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(texts.languageHeading, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            ChoiceBox(
              label: texts.languageEnglish,
              selected: locale.languageCode == 'en',
              onTap: () => unawaited(_setLanguage(const Locale('en'))),
            ),
            ChoiceBox(
              label: texts.languageArabic,
              selected: locale.languageCode == 'ar',
              onTap: () => unawaited(_setLanguage(const Locale('ar'))),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(texts.themeHeading, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            ChoiceBox(
              label: texts.themeSystem,
              selected: widget.choices.themeMode == ThemeMode.system,
              onTap: () =>
                  unawaited(widget.choices.setThemeMode(ThemeMode.system)),
            ),
            ChoiceBox(
              label: texts.themeLight,
              selected: widget.choices.themeMode == ThemeMode.light,
              onTap: () =>
                  unawaited(widget.choices.setThemeMode(ThemeMode.light)),
            ),
            ChoiceBox(
              label: texts.themeDark,
              selected: widget.choices.themeMode == ThemeMode.dark,
              onTap: () =>
                  unawaited(widget.choices.setThemeMode(ThemeMode.dark)),
            ),
          ],
        ),
        if (member != null) ...<Widget>[
          const SizedBox(height: 24),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              onPressed: () => unawaited(widget.session.signOut()),
              child: Text(texts.signOut),
            ),
          ),
        ],
      ],
    );
  }
}
