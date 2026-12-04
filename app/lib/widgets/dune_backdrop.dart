import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/movie_theme.dart';

/// Layered dune silhouettes across the bottom of the screen, with a faint
/// warm haze on the horizon and a slow glint of light drifting along the
/// front ridge. One cheap repaint per frame; nothing else moves. Draws
/// nothing for a look without dunes ([MovieTheme.dunes] empty).
class DuneBackdrop extends StatelessWidget {
  const DuneBackdrop({super.key, this.heightFactor = 0.34});

  /// Share of the screen height the dunes take.
  final double heightFactor;

  @override
  Widget build(BuildContext context) {
    final theme = MovieTheme.of(context);
    // A look without dunes gets nothing, not even the glint's animation.
    if (theme.dunes.isEmpty) return const SizedBox.shrink();
    return _Dunes(theme: theme, heightFactor: heightFactor);
  }
}

class _Dunes extends StatefulWidget {
  const _Dunes({required this.theme, required this.heightFactor});
  final MovieTheme theme;
  final double heightFactor;

  @override
  State<_Dunes> createState() => _DunesState();
}

class _DunesState extends State<_Dunes> with SingleTickerProviderStateMixin {
  late final AnimationController _glint;

  @override
  void initState() {
    super.initState();
    _glint = AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();
  }

  @override
  void dispose() {
    _glint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: FractionallySizedBox(
          heightFactor: widget.heightFactor,
          widthFactor: 1,
          alignment: Alignment.bottomCenter,
          child: CustomPaint(painter: _DunePainter(widget.theme, _glint)),
        ),
      ),
    );
  }
}

class _DunePainter extends CustomPainter {
  _DunePainter(this.theme, this.glint) : super(repaint: glint);

  final MovieTheme theme;
  final Animation<double> glint;

  /// Ridge height at x (0..1) for a layer: two gentle waves per layer.
  static double _ridge(int layer, double x) {
    const shapes = [
      (base: 0.10, a1: 0.07, f1: 1.1, p1: 0.6, a2: 0.025, f2: 2.7, p2: 1.9),
      (base: 0.34, a1: 0.08, f1: 0.9, p1: 2.4, a2: 0.03, f2: 2.2, p2: 0.4),
      (base: 0.58, a1: 0.07, f1: 0.8, p1: 4.1, a2: 0.025, f2: 1.8, p2: 2.8),
    ];
    final s = shapes[layer];
    return s.base +
        s.a1 * math.sin(x * math.pi * 2 * s.f1 + s.p1) +
        s.a2 * math.sin(x * math.pi * 2 * s.f2 + s.p2);
  }

  Path _ridgePath(int layer, Size size) {
    final path = Path();
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final x = i / steps;
      final point = Offset(x * size.width, _ridge(layer, x) * size.height);
      i == 0 ? path.moveTo(point.dx, point.dy) : path.lineTo(point.dx, point.dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Warm haze where the sky meets the dunes; fades to nothing at the top
    // edge so there's no visible seam with the screen above.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            theme.accent.withValues(alpha: 0),
            theme.accent.withValues(alpha: 0.07),
            theme.accent.withValues(alpha: 0),
          ],
          stops: const [0, 0.3, 0.7],
        ).createShader(rect),
    );

    for (var layer = 0; layer < theme.dunes.length && layer < 3; layer++) {
      final ridge = _ridgePath(layer, size);
      final body = Path.from(ridge)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      final color = theme.dunes[layer];
      canvas.drawPath(
        body,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color, Color.lerp(color, theme.background, 0.55)!],
          ).createShader(rect),
      );
      // Hairline of light on every ridge.
      canvas.drawPath(
        ridge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = theme.text.withValues(alpha: 0.05 + layer * 0.02),
      );
    }

    // The glint: a soft band of light sliding along the front ridge.
    final front = _ridgePath(math.min(theme.dunes.length, 3) - 1, size);
    final center = glint.value * 1.6 - 0.3; // starts and ends off-screen
    canvas.drawPath(
      front,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [
            theme.text.withValues(alpha: 0),
            theme.text.withValues(alpha: 0.45),
            theme.text.withValues(alpha: 0),
          ],
          stops: [center - 0.12, center, center + 0.12].map((s) => s.clamp(0.0, 1.0)).toList(),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_DunePainter old) => old.theme != theme || old.glint != glint;
}
