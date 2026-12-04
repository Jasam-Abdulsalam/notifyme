import 'package:flutter/material.dart';

/// The look of a watched movie: colours for the screens and the drawn
/// dunes. Lives with the watch config, so each movie can have its own look.
/// Read it in widgets with `MovieTheme.of(context)`.
@immutable
class MovieTheme extends ThemeExtension<MovieTheme> {
  const MovieTheme({
    required this.background,
    required this.surface,
    required this.text,
    required this.muted,
    required this.accent,
    required this.dunes,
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

  /// Dune layers, back to front.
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
    List<Color>? dunes,
  }) =>
      MovieTheme(
        background: background ?? this.background,
        surface: surface ?? this.surface,
        text: text ?? this.text,
        muted: muted ?? this.muted,
        accent: accent ?? this.accent,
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
  dunes: [Color(0xFF1C150F), Color(0xFF261C13), Color(0xFF322418)],
);
