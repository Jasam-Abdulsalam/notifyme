import 'package:flutter/material.dart';

import '../filters.dart';
import 'common.dart';

/// "Any date", or the chosen dates (tap one to remove it) plus "Add date".
class DateFilterPills extends StatelessWidget {
  const DateFilterPills({super.key, required this.dates, required this.onChanged});

  /// yyyyMMdd, sorted.
  final List<String> dates;
  final ValueChanged<List<String>> onChanged;

  Future<void> _add(BuildContext context) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDate: today,
      helpText: 'Alert only for this date',
    );
    if (picked == null) return;
    final key = dateKeyOf(picked);
    if (!dates.contains(key)) onChanged([...dates, key]..sort());
  }

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (dates.isEmpty) Pill(label: 'Any date', selected: true, onTap: () {}),
          for (final d in dates)
            Pill(
              label: dateKeyLabel(d),
              selected: true,
              icon: Icons.close_rounded,
              onTap: () => onChanged([...dates]..remove(d)),
            ),
          Pill(label: '+ Add date', onTap: () => _add(context)),
        ],
      );
}

/// "Any time", or a "from – until" window picked with two time pickers.
class TimeFilterPills extends StatelessWidget {
  const TimeFilterPills({super.key, required this.window, required this.onChanged})
      : anyTime = true,
        fromHelp = 'Shows starting from',
        untilHelp = 'Shows starting until';

  /// Just the window pill, no "Any time" (e.g. quiet hours).
  const TimeFilterPills.single({
    super.key,
    required TimeWindow this.window,
    required this.onChanged,
    required this.fromHelp,
    required this.untilHelp,
  }) : anyTime = false;

  final TimeWindow? window;
  final ValueChanged<TimeWindow?> onChanged;
  final bool anyTime;
  final String fromHelp;
  final String untilHelp;

  static TimeOfDay _tod(DayMinutes m) => TimeOfDay(hour: m ~/ 60, minute: m % 60);

  Future<void> _pick(BuildContext context) async {
    final current = window ?? const TimeWindow(18 * 60, 22 * 60 + 30);
    final from = await showTimePicker(
      context: context,
      initialTime: _tod(current.from),
      helpText: fromHelp,
    );
    if (from == null || !context.mounted) return;
    final until = await showTimePicker(
      context: context,
      initialTime: _tod(current.until),
      helpText: untilHelp,
    );
    if (until == null) return;
    onChanged(TimeWindow(from.hour * 60 + from.minute, until.hour * 60 + until.minute));
  }

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (anyTime) Pill(label: 'Any time', selected: window == null, onTap: () => onChanged(null)),
          Pill(
            label: window?.label ?? 'Pick times',
            selected: window != null && anyTime,
            icon: Icons.schedule_rounded,
            onTap: () => _pick(context),
          ),
        ],
      );
}
