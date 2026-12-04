import 'package:flutter/material.dart';

import 'filters.dart';
import 'theme/app_theme.dart';
import 'theme/movie_theme.dart';
import 'watch_config.dart';
import 'watch_service.dart';
import 'watch_state.dart';
import 'watch_store.dart';
import 'widgets/common.dart';
import 'widgets/dune_backdrop.dart';
import 'widgets/filter_controls.dart';
import 'widgets/motion.dart';

/// One watch: its status, dates and activity, plus its settings. Uses the
/// watch's own look (MovieTheme), which can be changed here.
class WatchDetailScreen extends StatefulWidget {
  const WatchDetailScreen({super.key, required this.config});
  final WatchConfig config;

  @override
  State<WatchDetailScreen> createState() => _WatchDetailScreenState();
}

class _WatchDetailScreenState extends State<WatchDetailScreen> with ServiceUpdates {
  late WatchConfig _config = widget.config;
  WatchState? _state;
  bool _running = false;

  @override
  Future<void> refresh() async {
    final state = await WatchState.load(_config.id);
    final running = await WatchService.isRunning;
    if (mounted) {
      setState(() {
        _state = state;
        _running = running;
      });
    }
  }

  Future<void> _edit(WatchConfig updated) async {
    setState(() => _config = updated);
    await WatchStore.update(updated);
    WatchService.watchesChanged();
  }

  /// Test the whole flow: the background service runs a real check, pretends
  /// the next closed date just opened, and alerts.
  void _simulateOpening() {
    WatchService.simulateOpen(_config.id);
    final how = _config.alertStyle == AlertStyle.alarm ? 'The alarm should ring' : 'A notification should arrive';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 6),
      content: Text('Simulating: lock your phone now. $how within about a minute.'),
    ));
  }

  Future<void> _remove() async {
    final m = MovieTheme.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: m.surface,
        title: Text('Stop watching this?', style: AppType.body(18, weight: 700, color: m.text)),
        content: Text(
          '${_config.label} at ${_config.theatreName} will be removed, with its history.',
          style: AppType.body(14, color: m.muted),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove', style: TextStyle(color: StatusCard.pausedColor)),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await WatchStore.remove(_config.id);
    WatchService.watchesChanged();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // The watch's own look; animates when changed with the Look setting.
    return AnimatedTheme(
      data: buildAppTheme(_config.theme),
      duration: Motion.medium,
      child: Builder(builder: _buildPage),
    );
  }

  Widget _buildPage(BuildContext context) {
    final m = MovieTheme.of(context);
    final state = _state;
    final checking = state?.status == WatchStatus.checking;
    final canAct = _running && !checking;

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: Align(alignment: Alignment.bottomCenter, child: DuneBackdrop())),
          SafeArea(
            child: state == null
                ? const SizedBox.shrink()
                : ListView(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 120),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: Icon(Icons.arrow_back_rounded, color: m.text),
                          tooltip: 'Back',
                        ),
                      ),
                      const SizedBox(height: 16),
                      reveal(0, _Hero(config: _config)),
                      const SizedBox(height: 28),
                      reveal(1, StatusCard.forWatch(context, state, running: _running)),
                      const SizedBox(height: 32),
                      if (state.dates.isNotEmpty) ...[
                        reveal(2, Section(label: 'DATES', child: DateStrip(dates: state.dates))),
                        const SizedBox(height: 32),
                      ],
                      reveal(
                        3,
                        Row(
                          children: [
                            Expanded(
                              child: GhostButton(
                                icon: Icons.refresh_rounded,
                                label: 'Check now',
                                onTap: canAct ? () => WatchService.checkNow(_config.id) : null,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: GhostButton(
                                icon: Icons.science_outlined,
                                label: 'Test alert',
                                onTap: canAct ? _simulateOpening : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 40),
                      reveal(
                        4,
                        Section(
                          label: 'ONLY ALERT FOR',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DateFilterPills(
                                dates: _config.onlyDates,
                                onChanged: (v) => _edit(_config.copyWith(onlyDates: v)),
                              ),
                              const SizedBox(height: 10),
                              TimeFilterPills(
                                window: _config.showsBetween,
                                onChanged: (v) => _edit(_config.copyWith(showsBetween: () => v)),
                              ),
                              const SizedBox(height: 12),
                              Text(_filterSummary(_config), style: AppType.body(12.5, color: m.muted)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),
                      reveal(
                        4,
                        Section(
                          label: 'ALERT ME WITH',
                          child: ChoicePills<AlertStyle>(
                            options: const {AlertStyle.alarm: 'Alarm', AlertStyle.notification: 'Notification'},
                            selected: _config.alertStyle,
                            onSelected: (v) => _edit(_config.copyWith(alertStyle: v)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),
                      reveal(
                        5,
                        Section(
                          label: 'LOOK',
                          child: ChoicePills<String>(
                            options: {for (final e in kMovieThemes.entries) e.key: e.value.name},
                            selected: _config.themeId,
                            onSelected: (v) => _edit(_config.copyWith(themeId: v)),
                          ),
                        ),
                      ),
                      if (state.log.isNotEmpty) ...[
                        const SizedBox(height: 40),
                        reveal(6, Section(label: 'ACTIVITY', child: ActivityList(entries: state.log))),
                      ],
                      const SizedBox(height: 32),
                      GhostButton(
                        icon: Icons.delete_outline_rounded,
                        label: 'Remove this watch',
                        color: StatusCard.pausedColor,
                        onTap: _remove,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// e.g. "Alerts when 23 DEC opens with a show 6:00 PM – 10:30 PM."
String _filterSummary(WatchConfig c) {
  final dates = c.onlyDates.isEmpty ? 'any new date' : c.onlyDates.map(dateKeyLabel).join(', ');
  final time = c.showsBetween == null ? '' : ' with a show ${c.showsBetween!.label}';
  return 'Alerts when $dates opens at ${c.theatreName}$time.';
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
    // Names up to ~22 letters shrink to fit one line; longer ones wrap.
    final oneLine = main.length <= 22;
    final mainSize = main.length <= 8 ? 52.0 : 40.0;
    final mainText = Text(
      main,
      maxLines: oneLine ? 1 : 3,
      style: AppType.display(mainSize, weight: 700, spacing: mainSize / 6.5, color: m.text, family: m.displayFont),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('NOW WATCHING', style: AppType.eyebrow(m.muted)),
        const SizedBox(height: 14),
        oneLine ? FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: mainText) : mainText,
        if (sub != null) ...[
          const SizedBox(height: 6),
          Text(
            sub,
            style: AppType.display(17, weight: 500, spacing: 6, color: m.text.withValues(alpha: 0.75), family: m.displayFont),
          ),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            if (config.format.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: m.accent.withValues(alpha: 0.6)),
                ),
                child: Text(config.format, style: AppType.body(11, weight: 700, spacing: 1.6, color: m.accent)),
              ),
              const SizedBox(width: 12),
            ],
            Flexible(
              child: Text(
                config.city.isEmpty ? config.theatreName : '${config.theatreName} · ${config.city}',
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
