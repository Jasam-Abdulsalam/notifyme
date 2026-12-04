import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'alert_notifier.dart';
import 'theme/app_theme.dart';
import 'theme/movie_theme.dart';
import 'widgets/dune_backdrop.dart';
import 'widgets/motion.dart';

/// Full-screen alarm, shown over the lock screen when a date opens (or when
/// the alarm notification is tapped). Both buttons stop the ringing.
class AlarmScreen extends StatefulWidget {
  const AlarmScreen({super.key, required this.alarm, required this.notifier});

  final BookingAlarm alarm;
  final AlertNotifier notifier;

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen> with SingleTickerProviderStateMixin {
  /// Slow swell of the glow behind the date: the screen's only movement.
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _book() async {
    await widget.notifier.stopAlarm(widget.alarm.id);
    // Opens the BookMyShow app if installed, otherwise the browser.
    await launchUrl(Uri.parse(widget.alarm.url), mode: LaunchMode.externalApplication);
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _stop() async {
    await widget.notifier.stopAlarm(widget.alarm.id);
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final alarm = widget.alarm;
    final parts = alarm.dateLabel.split(' '); // ["21", "DEC"]

    return Scaffold(
      body: Stack(
        children: [
          // Warm glow behind the date.
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) {
                final t = Curves.easeInOut.transform(_pulse.value);
                return DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.25),
                      radius: 0.75 + 0.1 * t,
                      colors: [m.accent.withValues(alpha: 0.22 + 0.10 * t), m.accent.withValues(alpha: 0)],
                    ),
                  ),
                );
              },
            ),
          ),
          const Positioned.fill(child: Align(alignment: Alignment.bottomCenter, child: DuneBackdrop(heightFactor: 0.3))),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
              child: Column(
                children: [
                  Reveal(
                    child: Text(
                      alarm.isTest ? 'TEST ALARM' : 'BOOKING IS OPEN',
                      style: AppType.eyebrow(m.accent),
                    ),
                  ),
                  const Spacer(flex: 2),
                  Reveal(
                    delay: const Duration(milliseconds: 120),
                    child: Column(
                      children: [
                        Text(parts.first, style: AppType.display(120, weight: 700, spacing: 2, color: m.text, family: m.displayFont)),
                        if (parts.length > 1)
                          Text(parts[1], style: AppType.display(28, weight: 600, spacing: 14, color: m.text, family: m.displayFont)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Reveal(
                    delay: const Duration(milliseconds: 240),
                    child: Column(
                      children: [
                        Text(
                          alarm.movie.toUpperCase(),
                          textAlign: TextAlign.center,
                          style: AppType.display(16, weight: 600, spacing: 3, color: m.text.withValues(alpha: 0.85), family: m.displayFont),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          alarm.theatre,
                          textAlign: TextAlign.center,
                          style: AppType.body(15, color: m.muted),
                        ),
                        if (alarm.times.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final t in alarm.times)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: m.accent.withValues(alpha: 0.6)),
                                  ),
                                  child: Text(t, style: AppType.body(14, weight: 700, color: m.text, tabular: true)),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Spacer(flex: 3),
                  Reveal(
                    delay: const Duration(milliseconds: 360),
                    child: Column(
                      children: [
                        _AlarmButton(label: 'Book on BookMyShow', filled: true, onTap: _book),
                        const SizedBox(height: 12),
                        _AlarmButton(label: alarm.rings ? 'Stop alarm' : 'Close', filled: false, onTap: _stop),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlarmButton extends StatelessWidget {
  const _AlarmButton({required this.label, required this.filled, required this.onTap});
  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 62,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? m.accent : m.background.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(31),
          border: Border.all(color: filled ? m.accent : m.text.withValues(alpha: 0.35)),
          boxShadow: filled
              ? [BoxShadow(color: m.accent.withValues(alpha: 0.22), blurRadius: 22, offset: const Offset(0, 4))]
              : null,
        ),
        child: Text(label, style: AppType.body(17, weight: 700, color: filled ? _onAccent(m) : m.text)),
      ),
    );
  }
}

/// Text on the accent colour: dark on a light accent (desert orange), white on a deep one (cinema red).
Color _onAccent(MovieTheme m) => m.accent.computeLuminance() > 0.2 ? m.background : Colors.white;
