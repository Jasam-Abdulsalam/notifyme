import 'package:flutter/material.dart';

/// The look of a watched movie: colours, title font and drawn art. Chosen
/// per watch (WatchConfig.themeId), so each movie can have its own look.
/// Read it in widgets with `MovieTheme.of(context)`.
@immutable
class MovieTheme extends ThemeExtension<MovieTheme> {
  const MovieTheme({
    required this.background,
    required this.surface,
    required this.text,
    required this.muted,
    required this.accent,
    required this.displayFont,
    this.dunes = const [],
  });

  /// Screen background (near-black for the desert-night look).
  final Color background;

  /// Cards and tiles, slightly lifted from the background.
  final Color surface;

  /// Main text.
  final Color text;

  /// Secondary text, closed dates, hairlines.
  final Color muted;

  /// The one bright colour: status dot, primary button, alarm glow.
  final Color accent;

  /// Font family for titles and big dates (a bundled variable font).
  final String displayFont;

  /// Dune layers, back to front. Empty: no drawn dunes.
  final List<Color> dunes;

  Color get hairline => text.withValues(alpha: 0.10);

  static MovieTheme of(BuildContext context) => Theme.of(context).extension<MovieTheme>()!;

  @override
  MovieTheme copyWith({
    Color? background,
    Color? surface,
    Color? text,
    Color? muted,
    Color? accent,
    String? displayFont,
    List<Color>? dunes,
  }) =>
      MovieTheme(
        background: background ?? this.background,
        surface: surface ?? this.surface,
        text: text ?? this.text,
        muted: muted ?? this.muted,
        accent: accent ?? this.accent,
        displayFont: displayFont ?? this.displayFont,
        dunes: dunes ?? this.dunes,
      );

  @override
  MovieTheme lerp(MovieTheme? other, double t) => t < 0.5 || other == null ? this : other;
}

/// Desert night: near-black sky, sand text, spice-orange accent.
const kDesertNightTheme = MovieTheme(
  background: Color(0xFF0D0A07),
  surface: Color(0xFF17120D),
  text: Color(0xFFEADBC4),
  muted: Color(0xFF8A7A66),
  accent: Color(0xFFE0782F),
  displayFont: 'Cinzel',
  dunes: [Color(0xFF1C150F), Color(0xFF261C13), Color(0xFF322418)],
);

/// Neutral cinema look: the brand's black and red with a modern bold sans.
/// Default for new watches; also the app's own (home screen) look.
const kCinemaTheme = MovieTheme(
  background: Color(0xFF0B0B0D),
  surface: Color(0xFF161618),
  text: Color(0xFFF4F1EC),
  muted: Color(0xFF8E8A86),
  accent: Color(0xFFE5323B),
  displayFont: 'Manrope',
);

const kDefaultThemeId = 'cinema';

/// Looks a watch can use, by id (the id is what gets saved).
const kMovieThemes = {
  'cinema': (name: 'Cinema', theme: kCinemaTheme),
  'desert': (name: 'Desert night', theme: kDesertNightTheme),
};
