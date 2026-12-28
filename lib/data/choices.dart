import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Choices extends ChangeNotifier {
  Choices({this._prefs, this._themeMode = ThemeMode.system, this._locale});

  static const String _themeKey = 'passalong.themeMode';
  static const String _localeKey = 'passalong.locale';

  final SharedPreferences? _prefs;
  ThemeMode _themeMode;
  Locale? _locale;

  ThemeMode get themeMode => _themeMode;
  Locale? get locale => _locale;

  static Future<Choices> load([SharedPreferences? prefs]) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    final savedTheme = store.getString(_themeKey);
    final savedLocale = store.getString(_localeKey);
    return Choices(
      prefs: store,
      themeMode: _parseTheme(savedTheme),
      locale: _parseLocale(savedLocale),
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) {
      return;
    }
    _themeMode = mode;
    notifyListeners();
    final store = _prefs;
    if (store == null) {
      return;
    }
    switch (mode) {
      case ThemeMode.system:
        await store.remove(_themeKey);
      case ThemeMode.light:
        await store.setString(_themeKey, 'light');
      case ThemeMode.dark:
        await store.setString(_themeKey, 'dark');
    }
  }

  Future<void> toggleTheme(Brightness currentBrightness) async {
    final next = currentBrightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    await setThemeMode(next);
  }

  Future<void> setLocale(Locale? locale) async {
    if (_locale == locale) {
      return;
    }
    _locale = locale;
    notifyListeners();
    final store = _prefs;
    if (store == null) {
      return;
    }
    if (locale == null) {
      await store.remove(_localeKey);
    } else {
      await store.setString(_localeKey, locale.languageCode);
    }
  }

  Future<void> toggleLocale(Locale currentLocale) async {
    final next = currentLocale.languageCode == 'ar'
        ? const Locale('en')
        : const Locale('ar');
    await setLocale(next);
  }

  static ThemeMode _parseTheme(String? raw) {
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  static Locale? _parseLocale(String? raw) {
    return switch (raw) {
      'en' => const Locale('en'),
      'ar' => const Locale('ar'),
      _ => null,
    };
  }
}
