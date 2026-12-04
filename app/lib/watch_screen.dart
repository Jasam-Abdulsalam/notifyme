import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import 'bms_page_reader.dart';
import 'theme/app_theme.dart';
import 'theme/movie_theme.dart';
import 'watch_config.dart';
import 'watch_service.dart';
import 'watch_state.dart';
import 'widgets/dune_backdrop.dart';
import 'widgets/logo.dart';
import 'widgets/motion.dart';

/// Shows what the background service is doing. Closing this screen doesn't
/// stop the checks; only "Stop watching" does.
class WatchScreen extends StatefulWidget {
  const WatchScreen({super.key, required this.config});
  final WatchConfig config;

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  WatchState? _state;
  bool _running = false;
  bool _busy = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    FlutterForegroundTask.addTaskDataCallback(_onServiceUpdate);
    // Refresh when coming back to the app; the service kept working meanwhile.
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _refresh();
  }

  @override
  void dispose() {
    FlutterForegroundTask.removeTaskDataCallback(_onServiceUpdate);
    _lifecycle.dispose();
    super.dispose();
  }

  void _onServiceUpdate(Object _) => _refresh();

  Future<void> _refresh() async {
    final state = await WatchState.load();
    final running = await WatchService.isRunning;
    if (mounted) {
      setState(() {
        _state = state;
        _running = running;
      });
    }
  }

  Future<void> _toggle() async {
    setState(() => _busy = true);
    final result = _running ? await WatchService.stop() : await WatchService.start();
    if (result is ServiceRequestFailure && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t start: ${result.error}')));
    }
    await _refresh();
    if (mounted) setState(() => _busy = false);
  }

  /// Test the whole flow: the background service runs a real check, pretends
  /// the next closed date just opened, and rings the alarm.
  void _simulateOpening() {
    WatchService.simulateOpen();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      duration: Duration(seconds: 6),
      content: Text('Simulating: lock your phone now. The alarm should ring within about a minute.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final state = _state;
    final checking = state?.status == WatchStatus.checking;

    // Sections appear one after another on open.
    Widget reveal(int i, Widget child) =>
        Reveal(delay: Duration(milliseconds: 80 + i * 70), child: child);

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: Align(alignment: Alignment.bottomCenter, child: DuneBackdrop())),
          SafeArea(
            child: state == null
                ? const SizedBox.shrink()
                : ListView(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 120),
                    children: [
                      reveal(0, const _Brand()),
                      const SizedBox(height: 36),
                      reveal(1, _Hero(config: widget.config)),
                      const SizedBox(height: 28),
                      reveal(2, _StatusCard(state: state, running: _running)),
                      const SizedBox(height: 32),
                      if (state.dates.isNotEmpty) ...[
                        reveal(3, _Section(label: 'DATES', child: _DateStrip(dates: state.dates))),
                        const SizedBox(height: 32),
                      ],
                      reveal(
                        4,
                        Column(
                          children: [
                            _PrimaryButton(
                              label: _running ? 'Stop watching' : 'Start watching',
                              // Red while watching, so stopping reads as a deliberate action.
                              color: _running ? BrandColors.red : m.accent,
                              textColor: _running ? Colors.white : m.background,
                              onTap: _busy ? null : _toggle,
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _GhostButton(
                                    icon: Icons.refresh_rounded,
                                    label: 'Check now',
                                    onTap: _running && !checking ? WatchService.checkNow : null,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _GhostButton(
                                    icon: Icons.science_outlined,
                                    label: 'Test alarm',
                                    onTap: _running && !checking ? _simulateOpening : null,
                                  ),
                                ),
                              ],
                            ),
                            if (_running) ...[
                              const SizedBox(height: 14),
                              Text(
                                'You can close the app. Checks keep running quietly.',
                                textAlign: TextAlign.center,
                                style: AppType.body(12, color: m.muted),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (state.log.isNotEmpty) ...[
                        const SizedBox(height: 40),
                        reveal(5, _Section(label: 'ACTIVITY', child: _ActivityList(entries: state.log))),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return Row(
      children: [
        const NotifymeLogo(size: 26),
        const SizedBox(width: 10),
        Wordmark(size: 19, color: m.text),
      ],
    );
  }
}

/// Movie title, split at ":" so the main name can be big: "DUNE" / "PART THREE".
class _Hero extends StatelessWidget {
  const _Hero({required this.config});
  final WatchConfig config;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final parts = config.movieTitle.split(':');
    final main = parts.first.trim().toUpperCase();
    final sub = parts.length > 1 ? parts.sublist(1).join(':').trim().toUpperCase() : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('NOW WATCHING', style: AppType.eyebrow(m.muted)),
        const SizedBox(height: 14),
        Text(main, style: AppType.display(52, weight: 700, spacing: 8, color: m.text)),
        if (sub != null) ...[
          const SizedBox(height: 6),
          Text(sub, style: AppType.display(17, weight: 500, spacing: 6, color: m.text.withValues(alpha: 0.75))),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: m.accent.withValues(alpha: 0.6)),
              ),
              child: Text(config.format, style: AppType.body(11, weight: 700, spacing: 1.6, color: m.accent)),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                '${config.theatreName} · ${config.city}',
                overflow: TextOverflow.ellipsis,
                style: AppType.body(14, weight: 500, color: m.text.withValues(alpha: 0.7)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.state, required this.running});
  final WatchState state;
  final bool running;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final (title, subtitle, dotColor, alive) = !running
        ? ('Not watching', 'Tap Start to begin checking every 20 minutes.', m.muted, false)
        : switch (state.status) {
            WatchStatus.checking => ('Checking BookMyShow…', 'Reading the latest dates.', m.accent, true),
            WatchStatus.waiting => ('Watching', _times(state), m.accent, true),
            WatchStatus.stopped => (
                'Paused',
                state.stopReason ?? 'Check BookMyShow yourself, then tap Check now.',
                const Color(0xFFD9534F),
                false,
              ),
          };

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 18, 16),
      decoration: BoxDecoration(
        color: m.surface.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: m.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BreathingDot(color: dotColor, active: alive),
          const SizedBox(width: 6),
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.medium,
              // Keep text left-aligned while it cross-fades (default centres it).
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topLeft,
                children: [...previous, ?current],
              ),
              child: Column(
                key: ValueKey(title + subtitle),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 2),
                  Text(title, style: AppType.body(17, weight: 650, color: m.text)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: AppType.body(13, color: m.muted, tabular: true)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _times(WatchState s) {
    final next = s.nextCheck != null && s.nextCheck!.isAfter(DateTime.now())
        ? 'Next check ~${formatTime(s.nextCheck!)}'
        : 'Next check soon';
    return s.lastCheck == null ? next : '$next  ·  Last ${formatTime(s.lastCheck!)}';
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppType.eyebrow(MovieTheme.of(context).muted)),
          const SizedBox(height: 14),
          child,
        ],
      );
}

/// Calendar-style tiles: open dates lit in sand, closed ones faded.
class _DateStrip extends StatelessWidget {
  const _DateStrip({required this.dates});
  final List<DateCell> dates;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final d in dates) Padding(padding: const EdgeInsets.only(right: 8), child: _DateTile(date: d)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _legendDot(m.text, filled: true),
            const SizedBox(width: 6),
            Text('Open', style: AppType.body(12, color: m.muted)),
            const SizedBox(width: 16),
            _legendDot(m.muted, filled: false),
            const SizedBox(width: 6),
            Text('Not open yet', style: AppType.body(12, color: m.muted)),
          ],
        ),
      ],
    );
  }

  Widget _legendDot(Color c, {required bool filled}) => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: filled ? c : null,
          border: filled ? null : Border.all(color: c),
        ),
      );
}

class _DateTile extends StatelessWidget {
  const _DateTile({required this.date});
  final DateCell date;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final parts = date.label.toUpperCase().split(' '); // ["MON", "21", "DEC"]
    final open = date.open;
    final fg = open ? m.text : m.muted.withValues(alpha: 0.55);

    return AnimatedContainer(
      duration: Motion.slow,
      curve: Motion.curve,
      width: 54,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: open ? m.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: open ? m.text.withValues(alpha: 0.22) : m.hairline),
      ),
      child: Column(
        children: [
          Text(parts.first, style: AppType.body(10, weight: 700, spacing: 1.4, color: fg)),
          const SizedBox(height: 6),
          Text(parts.length > 1 ? parts[1] : '', style: AppType.display(22, weight: 600, spacing: 0, color: fg)),
          const SizedBox(height: 4),
          Text(parts.length > 2 ? parts[2] : '', style: AppType.body(10, weight: 600, spacing: 1.2, color: fg)),
        ],
      ),
    );
  }
}

class _ActivityList extends StatelessWidget {
  const _ActivityList({required this.entries});
  final List<LogEntry> entries;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final shown = entries.take(30).toList();
    return Column(
      children: [
        for (var i = 0; i < shown.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: i == 0 ? null : Border(top: BorderSide(color: m.hairline)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 70,
                  child: Text(formatTime(shown[i].time), style: AppType.body(12, color: m.muted, tabular: true)),
                ),
                Expanded(
                  child: Text(
                    shown[i].message,
                    style: AppType.body(13.5, color: m.text.withValues(alpha: 0.85), height: 1.45),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.color, required this.textColor, required this.onTap});
  final String label;
  final Color color;
  final Color textColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      // Colour and label cross-fade when switching Start <-> Stop.
      child: AnimatedContainer(
        duration: Motion.medium,
        curve: Motion.curve,
        height: 58,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(29),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.22), blurRadius: 20, offset: const Offset(0, 4))],
        ),
        child: AnimatedSwitcher(
          duration: Motion.medium,
          child: Text(
            label,
            key: ValueKey(label),
            style: AppType.body(16, weight: 700, spacing: 0.4, color: textColor),
          ),
        ),
      ),
    );
  }
}

class _GhostButton extends StatelessWidget {
  const _GhostButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: m.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: m.hairline),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: m.text.withValues(alpha: 0.8)),
            const SizedBox(width: 8),
            Text(label, style: AppType.body(14, weight: 600, color: m.text.withValues(alpha: 0.9))),
          ],
        ),
      ),
    );
  }
}
