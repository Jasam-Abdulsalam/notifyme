import 'package:flutter/material.dart';

import 'movie_theme.dart';

/// Typography. Both fonts are variable fonts bundled in assets/fonts, so
/// weight is set with [FontVariation] (FontWeight alone doesn't change them).
///
/// - Display (Cinzel): engraved, classical capitals for titles and big dates.
/// - Body (Manrope): clean modern sans for everything else.
abstract final class AppType {
  static const _display = 'Cinzel';
  static const _body = 'Manrope';

  /// Titles and big dates. Pass the watch's `MovieTheme.displayFont` so each
  /// movie keeps its own lettering (defaults to Cinzel).
  static TextStyle display(
    double size, {
    double weight = 600,
    double spacing = 1.2,
    Color? color,
    String? family,
  }) =>
      TextStyle(
        fontFamily: family ?? _display,
        fontSize: size,
        fontVariations: [FontVariation.weight(weight)],
        letterSpacing: spacing,
        height: 1.1,
        color: color,
      );

  static TextStyle body(
    double size, {
    double weight = 450,
    double spacing = 0,
    double height = 1.4,
    Color? color,
    bool tabular = false,
  }) =>
      TextStyle(
        fontFamily: _body,
        fontSize: size,
        fontVariations: [FontVariation.weight(weight)],
        letterSpacing: spacing,
        height: height,
        color: color,
        fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
      );

  /// Small, wide-spaced capitals above sections ("DATES", "ACTIVITY").
  static TextStyle eyebrow(Color color) => body(11, weight: 700, spacing: 2.4, color: color);
}

ThemeData buildAppTheme(MovieTheme m) {
  final scheme = ColorScheme.dark(
    primary: m.accent,
    onPrimary: m.background,
    secondary: m.text,
    onSecondary: m.background,
    surface: m.surface,
    onSurface: m.text,
  );
  return ThemeData(
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: m.background,
    fontFamily: 'Manrope',
    splashFactory: InkSparkle.splashFactory,
    snackBarTheme: SnackBarThemeData(
      backgroundColor: m.surface,
      contentTextStyle: AppType.body(14, color: m.text),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: m.hairline),
      ),
    ),
    extensions: [m],
  );
}
