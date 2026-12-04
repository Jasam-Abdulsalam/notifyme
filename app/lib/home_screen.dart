import 'package:flutter/material.dart';

import 'add_watch_screen.dart';
import 'filters.dart';
import 'theme/app_theme.dart';
import 'theme/movie_theme.dart';
import 'watch_config.dart';
import 'watch_detail_screen.dart';
import 'watch_service.dart';
import 'watch_state.dart';
import 'watch_store.dart';
import 'widgets/common.dart';
import 'widgets/filter_controls.dart';
import 'widgets/logo.dart';
import 'widgets/motion.dart';
import 'widgets/welcome.dart';

/// The list of watches, and the one switch for background watching. Uses
/// the movie-neutral brand look; each watch's own look is on its screen.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with ServiceUpdates {
  List<(WatchConfig, WatchState)>? _watches;
  bool _running = false;
  bool _toggling = false;
  DailyHours _quiet = kQuietHours;
  DailyHours _busy = kBusyHours;

  @override
  Future<void> refresh() async {
    final configs = await WatchStore.load();
    final watches = [for (final c in configs) (c, await WatchState.load(c.id))];
    final running = await WatchService.isRunning;
    final quiet = await DailyHours.load(kQuietHours);
    final busy = await DailyHours.load(kBusyHours);
    if (mounted) {
      setState(() {
        _watches = watches;
        _running = running;
        _quiet = quiet;
        _busy = busy;
      });
    }
  }

  Future<void> _toggle() async {
    setState(() => _toggling = true);
    await toggleWatching(context, running: _running);
    await refresh();
    if (mounted) setState(() => _toggling = false);
  }

  /// Saves quiet or busy hours; the service re-times its next check.
  Future<void> _setHours(DailyHours h) async {
    setState(() => h.key == kBusyHours.key ? _busy = h : _quiet = h);
    await h.save();
    WatchService.scheduleChanged();
  }

  Future<void> _add() async {
    await Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const AddWatchScreen()));
    await refresh();
  }

  Future<void> _open(WatchConfig config) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WatchDetailScreen(config: config)));
    await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final watches = _watches;
    // No watches yet: a welcome that explains the app. (If every watch is
    // removed while watching, the normal screen stays so Stop is reachable.)
    if (watches != null && watches.isEmpty && !_running) {
      return Scaffold(body: SafeArea(child: Welcome(onAdd: _add)));
    }

    return Scaffold(
      body: SafeArea(
        child: watches == null
            ? const SizedBox.shrink()
            : ListView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
                children: [
                  reveal(0, const _Brand()),
                  const SizedBox(height: 36),
                  reveal(1, _overview(context, watches)),
                  const SizedBox(height: 16),
                  reveal(
                    2,
                    Column(
                      children: [
                        PrimaryButton(
                          label: _running ? 'Stop watching' : 'Start watching',
                          // Red while watching, so stopping reads as a deliberate action.
                          color: _running ? BrandColors.red : m.text,
                          textColor: _running ? Colors.white : m.background,
                          onTap: _toggling || (watches.isEmpty && !_running) ? null : _toggle,
                        ),
                        if (_running) ...[
                          const SizedBox(height: 12),
                          Text(
                            'You can close the app. Checks keep running quietly.',
                            textAlign: TextAlign.center,
                            style: AppType.body(12, color: m.muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 36),
                  reveal(
                    3,
                    Section(
                      label: 'WATCHING',
                      child: Column(
                        children: [
                          if (watches.isEmpty) const _EmptyState(),
                          for (final (config, state) in watches) ...[
                            _WatchCard(config: config, state: state, running: _running, onTap: () => _open(config)),
                            const SizedBox(height: 10),
                          ],
                          const SizedBox(height: 4),
                          GhostButton(icon: Icons.add_rounded, label: 'Add a watch', onTap: _add),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 36),
                  reveal(
                    4,
                    Section(
                      label: 'BUSY HOURS',
                      child: _HoursCard(
                        hours: _busy,
                        about: 'When your theatre usually opens new dates. Checks every 10 minutes then, '
                            'instead of 20.',
                        fromHelp: 'Busy from',
                        untilHelp: 'Busy until',
                        onChanged: _setHours,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  reveal(
                    5,
                    Section(
                      label: 'QUIET HOURS',
                      child: _HoursCard(
                        hours: _quiet,
                        about: 'At night, a date opening shows a silent notification, and the alarm rings when '
                            'quiet hours end. Checks slow to once an hour.',
                        fromHelp: 'Quiet from',
                        untilHelp: 'Quiet until',
                        onChanged: _setHours,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _overview(BuildContext context, List<(WatchConfig, WatchState)> watches) {
    final m = MovieTheme.of(context);
    final paused = watches.where((w) => w.$2.status == WatchStatus.stopped).length;
    final checking = watches.any((w) => w.$2.status == WatchStatus.checking);
    final count = watches.length == 1 ? '1 movie' : '${watches.length} movies';

    if (!_running) {
      return StatusCard(
        title: 'Not watching',
        subtitle: watches.isEmpty ? 'Add a movie you\'re waiting to book to get started.' : 'Tap Start to check $count every 20 minutes.',
        dotColor: m.muted,
        alive: false,
      );
    }
    if (paused > 0) {
      return StatusCard(
        title: '$paused paused',
        subtitle: 'BookMyShow blocked a check. Open the watch and tap Check now.',
        dotColor: StatusCard.pausedColor,
        alive: false,
      );
    }
    return StatusCard(
      title: checking ? 'Checking BookMyShow…' : 'Watching $count',
      subtitle: _busy.on
          ? 'Every 20 minutes, every 10 in busy hours.'
          : 'Every 20 minutes, quietly in the background.',
      dotColor: m.accent,
      alive: true,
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

/// One watch in the list, with a touch of its own look (accent and title font).
class _WatchCard extends StatelessWidget {
  const _WatchCard({required this.config, required this.state, required this.running, required this.onTap});
  final WatchConfig config;
  final WatchState state;
  final bool running;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final own = config.theme;
    final paused = state.status == WatchStatus.stopped;
    final dot = paused ? StatusCard.pausedColor : (running ? own.accent : m.muted);

    return Pressable(
      onTap: onTap,
      child: Panel(
        padding: const EdgeInsets.fromLTRB(10, 14, 14, 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BreathingDot(color: dot, active: running && !paused),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 1),
                  Text(
                    config.movieTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.display(17, weight: 700, spacing: 0.6, color: m.text, family: own.displayFont),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [if (config.format.isNotEmpty) config.format, config.theatreName].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body(13, color: m.text.withValues(alpha: 0.7)),
                  ),
                  if (config.onlyDates.isNotEmpty || config.showsBetween != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (config.onlyDates.isNotEmpty) 'Only ${config.onlyDates.map(dateKeyLabel).join(', ')}',
                        if (config.showsBetween != null) config.showsBetween!.label,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body(12.5, weight: 600, color: own.accent, tabular: true),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        config.alertStyle == AlertStyle.alarm ? Icons.alarm_rounded : Icons.notifications_none_rounded,
                        size: 14,
                        color: m.muted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: Motion.medium,
                          layoutBuilder: (current, previous) =>
                              Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                          child: Text(
                            state.datesSummary,
                            key: ValueKey(state.datesSummary),
                            style: AppType.body(12.5, color: m.muted),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Icon(Icons.chevron_right_rounded, color: m.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Panel(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(Icons.local_movies_outlined, color: m.muted),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Nothing yet. Tap Add a watch, open the movie on BookMyShow, and notifyme will tell you when a new date opens.',
                style: AppType.body(13.5, color: m.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A daily period (busy or quiet hours): on/off, what it does, and its times.
class _HoursCard extends StatelessWidget {
  const _HoursCard({
    required this.hours,
    required this.about,
    required this.fromHelp,
    required this.untilHelp,
    required this.onChanged,
  });
  final DailyHours hours;
  final String about;
  final String fromHelp;
  final String untilHelp;
  final ValueChanged<DailyHours> onChanged;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  hours.on ? 'On' : 'Off',
                  style: AppType.body(17, weight: 650, color: m.text),
                ),
              ),
              Switch(
                value: hours.on,
                activeThumbColor: m.background,
                activeTrackColor: m.text,
                onChanged: (on) => onChanged(hours.copyWith(on: on)),
              ),
            ],
          ),
          Text(
            about,
            style: AppType.body(13, color: m.muted),
          ),
          AnimatedSize(
            duration: Motion.medium,
            curve: Motion.curve,
            alignment: Alignment.topLeft,
            child: hours.on
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TimeFilterPills.single(
                      window: hours.window,
                      fromHelp: fromHelp,
                      untilHelp: untilHelp,
                      onChanged: (w) => onChanged(hours.copyWith(window: w)),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
