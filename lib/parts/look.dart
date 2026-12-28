import 'package:flutter/material.dart' hide Ink;

import 'tokens.dart';

class Look extends ThemeExtension<Look> {
  const Look({required this.ink});

  final Ink ink;

  static Look of(BuildContext context) {
    final look = Theme.of(context).extension<Look>();
    assert(look != null, 'Look extension is missing from ThemeData.');
    return look!;
  }

  @override
  Look copyWith({Ink? ink}) => Look(ink: ink ?? this.ink);

  @override
  Look lerp(covariant ThemeExtension<Look>? other, double t) {
    if (other is! Look) {
      return this;
    }
    return Look(
      ink: Ink(
        page: Color.lerp(ink.page, other.ink.page, t) ?? ink.page,
        card: Color.lerp(ink.card, other.ink.card, t) ?? ink.card,
        raised: Color.lerp(ink.raised, other.ink.raised, t) ?? ink.raised,
        line: Color.lerp(ink.line, other.ink.line, t) ?? ink.line,
        ink: Color.lerp(ink.ink, other.ink.ink, t) ?? ink.ink,
        ink2: Color.lerp(ink.ink2, other.ink.ink2, t) ?? ink.ink2,
        ink3: Color.lerp(ink.ink3, other.ink.ink3, t) ?? ink.ink3,
        stamp: Color.lerp(ink.stamp, other.ink.stamp, t) ?? ink.stamp,
        tag: Color.lerp(ink.tag, other.ink.tag, t) ?? ink.tag,
        tagInk: Color.lerp(ink.tagInk, other.ink.tagInk, t) ?? ink.tagInk,
        ring: Color.lerp(ink.ring, other.ink.ring, t) ?? ink.ring,
        good: Color.lerp(ink.good, other.ink.good, t) ?? ink.good,
        bad: Color.lerp(ink.bad, other.ink.bad, t) ?? ink.bad,
      ),
    );
  }
}

ThemeData lightTheme() => _buildTheme(Brightness.light, Ink.light);

ThemeData darkTheme() => _buildTheme(Brightness.dark, Ink.dark);

ThemeData _buildTheme(Brightness brightness, Ink ink) {
  final clear = ink.page.withAlpha(0);
  final onAccent = brightness == Brightness.light ? ink.card : ink.page;
  final radius = BorderRadius.circular(Sizes.radius);
  final shape = RoundedRectangleBorder(borderRadius: radius);
  final fieldBorder = OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: ink.line),
  );

  final scheme = ColorScheme(
    brightness: brightness,
    primary: ink.stamp,
    onPrimary: onAccent,
    secondary: ink.ink2,
    onSecondary: ink.page,
    error: ink.bad,
    onError: onAccent,
    surface: ink.card,
    onSurface: ink.ink,
    surfaceContainerHighest: ink.raised,
    onSurfaceVariant: ink.ink2,
    outline: ink.line,
    outlineVariant: ink.line,
  );

  final textTheme = TextTheme(
    displaySmall: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textXl3,
      fontWeight: FontWeight.w600,
      color: ink.ink,
    ),
    headlineLarge: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textXl2,
      fontWeight: FontWeight.w600,
      color: ink.ink,
    ),
    headlineMedium: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textXl,
      fontWeight: FontWeight.w600,
      color: ink.ink,
    ),
    titleLarge: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textLg,
      fontWeight: FontWeight.w600,
      color: ink.ink,
    ),
    titleMedium: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textBase,
      fontWeight: FontWeight.w600,
      color: ink.ink,
    ),
    titleSmall: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textSm,
      fontWeight: FontWeight.w500,
      color: ink.ink,
    ),
    bodyLarge: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textBase,
      fontWeight: FontWeight.w400,
      color: ink.ink,
    ),
    bodyMedium: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textSm,
      fontWeight: FontWeight.w400,
      color: ink.ink,
    ),
    bodySmall: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textXs,
      fontWeight: FontWeight.w400,
      color: ink.ink2,
    ),
    labelLarge: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textSm,
      fontWeight: FontWeight.w500,
      color: ink.ink,
    ),
    labelMedium: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textXs,
      fontWeight: FontWeight.w500,
      color: ink.ink2,
    ),
    labelSmall: TextStyle(
      fontFamily: 'Plex',
      letterSpacing: 0,
      fontSize: Sizes.textXs,
      fontWeight: FontWeight.w400,
      color: ink.ink2,
    ),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: ink.page,
    fontFamily: 'Plex',
    textTheme: textTheme,
    shadowColor: clear,
    appBarTheme: AppBarTheme(
      backgroundColor: ink.page,
      foregroundColor: ink.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: clear,
      shadowColor: clear,
      shape: Border(bottom: BorderSide(color: ink.line)),
      titleTextStyle: TextStyle(
        fontFamily: 'Plex',
        letterSpacing: 0,
        fontSize: Sizes.textLg,
        fontWeight: FontWeight.w600,
        color: ink.ink,
      ),
    ),
    cardTheme: CardThemeData(
      color: ink.card,
      elevation: 0,
      surfaceTintColor: clear,
      shadowColor: clear,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: ink.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ink.card,
      contentPadding: const EdgeInsetsDirectional.symmetric(
        horizontal: 12,
        vertical: 14,
      ),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: ink.stamp, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: ink.bad),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: ink.bad, width: 1.5),
      ),
      labelStyle: TextStyle(color: ink.ink2),
      floatingLabelStyle: TextStyle(color: ink.stamp),
      hintStyle: TextStyle(color: ink.ink2),
      errorStyle: TextStyle(color: ink.bad, fontSize: Sizes.textXs),
      counterStyle: TextStyle(color: ink.ink2, fontSize: Sizes.textXs),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ink.stamp,
        foregroundColor: onAccent,
        disabledBackgroundColor: ink.raised,
        disabledForegroundColor: ink.ink2,
        minimumSize: const Size(48, 48),
        elevation: 0,
        shadowColor: clear,
        shape: shape,
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink.stamp,
        disabledForegroundColor: ink.ink2,
        minimumSize: const Size(48, 48),
        elevation: 0,
        shadowColor: clear,
        side: BorderSide(color: ink.line),
        shape: shape,
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ink.stamp,
        disabledForegroundColor: ink.ink2,
        minimumSize: const Size(48, 48),
        elevation: 0,
        shadowColor: clear,
        shape: shape,
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: ink.ink,
        minimumSize: const Size(48, 48),
        shape: shape,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: ink.card,
      surfaceTintColor: clear,
      shadowColor: clear,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Sizes.radius),
        ),
        side: BorderSide(color: ink.line),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: ink.card,
      surfaceTintColor: clear,
      shadowColor: clear,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: ink.line),
      ),
    ),
    dividerTheme: DividerThemeData(color: ink.line, thickness: 1, space: 1),
    extensions: <ThemeExtension<dynamic>>[Look(ink: ink)],
  );
}
