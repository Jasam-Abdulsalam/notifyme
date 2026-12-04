import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/movie_theme.dart';
import 'common.dart';
import 'logo.dart';
import 'motion.dart';

/// First-time home screen (no watches yet): what the app does, how, and
/// one button to start. Uses the movie-neutral brand look.
class Welcome extends StatelessWidget {
  const Welcome({super.key, required this.onAdd});
  final VoidCallback onAdd;

  static const _steps = [
    ('Open the movie', 'Browse BookMyShow right here in the app.'),
    ('Pick your theatre and a date', 'Optionally only certain dates or show times.'),
    ('We ring you', 'The moment a new date opens there, even with the app closed.'),
  ];

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: IntrinsicHeight(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Reveal(child: Wordmark(size: 19, color: m.text)),
                  const Spacer(flex: 2),
                  const Reveal(delay: Duration(milliseconds: 100), child: _RingingLogo()),
                  const SizedBox(height: 28),
                  Reveal(
                    delay: const Duration(milliseconds: 200),
                    child: Text.rich(
                      TextSpan(children: [
                        const TextSpan(text: 'Never miss\nthe '),
                        TextSpan(text: 'booking.', style: TextStyle(color: BrandColors.red)),
                      ]),
                      style: AppType.body(36, weight: 780, spacing: -0.8, height: 1.08, color: m.text),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Reveal(
                    delay: const Duration(milliseconds: 270),
                    child: Text(
                      'notifyme watches BookMyShow for you and rings like an alarm when your date opens.',
                      style: AppType.body(15, color: m.muted, height: 1.5),
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(height: 32),
                  for (var i = 0; i < _steps.length; i++)
                    Reveal(
                      delay: Duration(milliseconds: 360 + i * 90),
                      child: _Step(
                        number: i + 1,
                        title: _steps[i].$1,
                        detail: _steps[i].$2,
                        last: i == _steps.length - 1,
                      ),
                    ),
                  const Spacer(flex: 2),
                  const SizedBox(height: 28),
                  Reveal(
                    delay: const Duration(milliseconds: 680),
                    child: PrimaryButton(
                      label: '+ Add a movie',
                      color: BrandColors.red,
                      textColor: Colors.white,
                      onTap: onAdd,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      'Checks every 20 minutes, gently on battery.',
                      style: AppType.body(12, color: m.muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One numbered step, joined to the next by a thin line.
class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.detail, required this.last});
  final int number;
  final String title;
  final String detail;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: last ? BrandColors.red.withValues(alpha: 0.14) : m.surface,
                  border: Border.all(color: last ? BrandColors.red.withValues(alpha: 0.7) : m.hairline),
                ),
                child: Text(
                  '$number',
                  style: AppType.body(13, weight: 750, color: last ? BrandColors.red : m.text, tabular: true),
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 1,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: m.hairline,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 4, bottom: last ? 0 : 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppType.body(15.5, weight: 680, color: m.text)),
                  const SizedBox(height: 3),
                  Text(detail, style: AppType.body(13, color: m.muted, height: 1.45)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The logo on a soft red glow. It gives one small ring shortly after
/// appearing, then stays still.
class _RingingLogo extends StatefulWidget {
  const _RingingLogo();

  @override
  State<_RingingLogo> createState() => _RingingLogoState();
}

class _RingingLogoState extends State<_RingingLogo> with SingleTickerProviderStateMixin {
  late final AnimationController _ring;

  @override
  void initState() {
    super.initState();
    _ring = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
    Future.delayed(const Duration(milliseconds: 650), () {
      if (mounted) _ring.forward();
    });
  }

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      height: 112,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Soft red glow that fades out well beyond the tile.
          Positioned(
            left: -64,
            top: -64,
            right: -64,
            bottom: -64,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(colors: [
                  BrandColors.red.withValues(alpha: 0.20),
                  BrandColors.red.withValues(alpha: 0.06),
                  BrandColors.red.withValues(alpha: 0),
                ], stops: const [0, 0.45, 1]),
              ),
            ),
          ),
          AnimatedBuilder(
            animation: _ring,
            builder: (context, _) {
              // A damped swing: a few small tilts that settle.
              final t = _ring.value;
              final swing = 0.22 * math.sin(t * math.pi * 5) * (1 - t);
              return NotifymeLogo(size: 88, swing: swing);
            },
          ),
        ],
      ),
    );
  }
}
