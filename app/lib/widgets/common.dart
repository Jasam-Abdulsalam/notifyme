import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../bms_page_reader.dart';
import '../theme/app_theme.dart';
import '../theme/movie_theme.dart';
import '../watch_service.dart';
import '../watch_state.dart';
import 'motion.dart';

/// For screens that show what the background service is doing: calls
/// [refresh] on open, when the service reports a change, and when the user
/// comes back to the app (the service kept working meanwhile).
mixin ServiceUpdates<T extends StatefulWidget> on State<T> {
  late final AppLifecycleListener _lifecycle;

  Future<void> refresh();

  void _onServiceUpdate(Object _) => refresh();

  @override
  void initState() {
    super.initState();
    FlutterForegroundTask.addTaskDataCallback(_onServiceUpdate);
    _lifecycle = AppLifecycleListener(onResume: refresh);
    refresh();
  }

  @override
  void dispose() {
    FlutterForegroundTask.removeTaskDataCallback(_onServiceUpdate);
    _lifecycle.dispose();
    super.dispose();
  }
}

/// Sections appear one after another when a screen opens.
Widget reveal(int i, Widget child) => Reveal(delay: Duration(milliseconds: 80 + i * 70), child: child);

class Section extends StatelessWidget {
  const Section({super.key, required this.label, required this.child});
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

/// A rounded card on the theme's surface colour.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(12, 14, 18, 16)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: m.surface.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: m.hairline),
      ),
      child: child,
    );
  }
}

/// Breathing dot plus a title and subtitle that cross-fade when they change.
class StatusCard extends StatelessWidget {
  const StatusCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.dotColor,
    required this.alive,
  });
  final String title;
  final String subtitle;
  final Color dotColor;
  final bool alive;

  /// The status of one watch.
  factory StatusCard.forWatch(BuildContext context, WatchState state, {required bool running}) {
    final m = MovieTheme.of(context);
    final (title, subtitle, dotColor, alive) = !running
        ? ('Not watching', 'Start watching on the home screen to check every 20 minutes.', m.muted, false)
        : switch (state.status) {
            WatchStatus.checking => ('Checking BookMyShow…', 'Reading the latest dates.', m.accent, true),
            WatchStatus.waiting => ('Watching', times(state), m.accent, true),
            WatchStatus.stopped => (
                'Paused',
                state.stopReason ?? 'Check BookMyShow yourself, then tap Check now.',
                pausedColor,
                false,
              ),
          };
    return StatusCard(title: title, subtitle: subtitle, dotColor: dotColor, alive: alive);
  }

  static const pausedColor = Color(0xFFD9534F);

  static String times(WatchState s) {
    final next = s.nextCheck != null && s.nextCheck!.isAfter(DateTime.now())
        ? 'Next check ~${formatTime(s.nextCheck!)}'
        : 'Next check soon';
    return s.lastCheck == null ? next : '$next  ·  Last ${formatTime(s.lastCheck!)}';
  }

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return Panel(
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
}

/// Calendar-style tiles: open dates lit, closed ones faded.
class DateStrip extends StatelessWidget {
  const DateStrip({super.key, required this.dates});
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
          Text(
            parts.length > 1 ? parts[1] : '',
            style: AppType.display(22, weight: 600, spacing: 0, color: fg, family: m.displayFont),
          ),
          const SizedBox(height: 4),
          Text(parts.length > 2 ? parts[2] : '', style: AppType.body(10, weight: 600, spacing: 1.2, color: fg)),
        ],
      ),
    );
  }
}

class ActivityList extends StatelessWidget {
  const ActivityList({super.key, required this.entries});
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

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.color,
    required this.textColor,
    required this.onTap,
  });
  final String label;
  final Color color;
  final Color textColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      // Colour and label cross-fade when switching (e.g. Start <-> Stop).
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

class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  /// Icon and label colour; defaults to the theme's text colour.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final fg = color ?? m.text;
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: m.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: m.hairline),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: fg.withValues(alpha: 0.8)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: AppType.body(14, weight: 600, color: fg.withValues(alpha: 0.9)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A rounded option button: filled when [selected].
class Pill extends StatelessWidget {
  const Pill({super.key, required this.label, required this.onTap, this.selected = false, this.icon});
  final String label;
  final VoidCallback? onTap;
  final bool selected;

  /// Shown after the label, e.g. a close icon on a removable choice.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final fg = selected ? m.background : m.text;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Motion.medium,
        curve: Motion.curve,
        padding: EdgeInsets.fromLTRB(16, 10, icon == null ? 16 : 12, 10),
        decoration: BoxDecoration(
          color: selected ? m.text : m.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? m.text : m.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: AppType.body(13.5, weight: 600, color: fg, tabular: true)),
            if (icon != null) ...[
              const SizedBox(width: 6),
              Icon(icon, size: 16, color: fg.withValues(alpha: 0.7)),
            ],
          ],
        ),
      ),
    );
  }
}

/// A row of pill options; the selected one is filled. Used for settings.
class ChoicePills<T> extends StatelessWidget {
  const ChoicePills({super.key, required this.options, required this.selected, required this.onSelected});
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final MapEntry(key: value, value: label) in options.entries)
            Pill(label: label, selected: value == selected, onTap: () => onSelected(value)),
        ],
      );
}

/// Shared "Start watching" handling: shows why the service didn't start.
Future<void> toggleWatching(BuildContext context, {required bool running}) async {
  final result = running ? await WatchService.stop() : await WatchService.start();
  if (result is ServiceRequestFailure && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t start: ${result.error}')));
  }
}
