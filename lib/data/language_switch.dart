import 'dart:ui';

import 'choices.dart';
import 'models.dart';
import 'session.dart';

/// Changes the language here at once, and then tells the member's account.
class LanguageSwitch {
  LanguageSwitch({required this.session, required this.choices});

  final Session session;
  final Choices choices;
  Language? _wanted;
  bool _telling = false;

  void forget() => _wanted = null;

  /// One request at a time, so that the last choice is the one that stays.
  Future<void> to(Locale next) async {
    _wanted = next.languageCode == 'ar' ? Language.ar : Language.en;
    await choices.setLocale(next);
    if (_telling) {
      return;
    }
    _telling = true;
    try {
      while (true) {
        final member = session.member;
        final wanted = _wanted;
        if (member == null || wanted == null || member.language == wanted) {
          return;
        }
        await session.changeMe(
          name: member.name,
          town: member.town,
          language: wanted,
        );
        if (session.member?.language != wanted) {
          return;
        }
      }
    } on Object {
      // Local language is already switched.
    } finally {
      _telling = false;
    }
  }
}
