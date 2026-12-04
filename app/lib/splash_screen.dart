import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme/app_theme.dart';
import 'widgets/logo.dart';

/// Short branded intro (~1.7 s) that continues from Android's own launch
/// screen (same background and logo): the bell gives one small ring, the
/// name settles in, then it fades into [next].
///
/// Uses the movie-neutral brand colours, not the watched movie's theme.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.next});
  final Widget next;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));

  Animation<double> _step(double from, double to, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _c, curve: Interval(from, to, curve: curve));

  late final _logo = _step(0.0, 0.30);
  late final _ring = _step(0.12, 0.55, Curves.linear);
  late final _word = _step(0.30, 0.72);
  late final _tagline = _step(0.48, 0.86);

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) => widget.next,
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ));
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// One gentle ring: a few swings that die out (about ±9° at first).
  double get _swing {
    final t = _ring.value;
    return 0.16 * math.sin(t * math.pi * 4) * (1 - t);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BrandColors.background,
      body: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(
                opacity: _logo.value,
                child: Transform.scale(
                  scale: 0.94 + 0.06 * _logo.value,
                  child: NotifymeLogo(size: 104, swing: _swing),
                ),
              ),
              const SizedBox(height: 28),
              Opacity(
                opacity: _word.value,
                child: Text(
                  'NOTIFYME',
                  // Letters settle from wide to their resting spacing.
                  style: AppType.display(24, weight: 700, spacing: 8 + 6 * (1 - _word.value), color: BrandColors.text),
                ),
              ),
              const SizedBox(height: 10),
              Opacity(
                opacity: _tagline.value,
                child: Text(
                  'Never miss the booking',
                  style: AppType.body(13, spacing: 0.6, color: BrandColors.muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
