import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'page_info.dart';

/// A time of day as minutes after midnight (0..1439).
typedef DayMinutes = int;

DayMinutes minutesOf(DateTime t) => t.hour * 60 + t.minute;

/// "7:30 PM" for 1170.
String formatMinutes(DayMinutes m) {
  final h = m ~/ 60, min = m % 60;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${min.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
}

/// Show times a watch cares about, e.g. 6:00 PM to 10:30 PM (inclusive).
/// [until] before [from] means the window runs past midnight.
class TimeWindow {
  const TimeWindow(this.from, this.until);
  final DayMinutes from;
  final DayMinutes until;

  bool contains(DayMinutes m) => from <= until ? m >= from && m <= until : m >= from || m <= until;

  String get label => '${formatMinutes(from)} – ${formatMinutes(until)}';

  Map<String, dynamic> toJson() => {'from': from, 'until': until};
  static TimeWindow? fromJson(Object? j) =>
      j is Map ? TimeWindow(j['from'] as int, j['until'] as int) : null;

  @override
  bool operator ==(Object other) => other is TimeWindow && other.from == from && other.until == until;
  @override
  int get hashCode => Object.hash(from, until);
}

/// An app-wide daily period that can be switched on, e.g. quiet hours
/// (11 PM to 7 AM) or busy hours (10 AM to 1 PM). Saved under [key].
class DailyHours {
  const DailyHours(this.key, {this.on = false, required this.window});
  final String key;
  final bool on;

  /// From [TimeWindow.from] until (not including) [TimeWindow.until].
  final TimeWindow window;

  /// Switched on and [now] is inside the window.
  bool covers(DateTime now) {
    if (!on) return false;
    final m = minutesOf(now);
    final w = window;
    return w.from <= w.until ? m >= w.from && m < w.until : m >= w.from || m < w.until;
  }

  DailyHours copyWith({bool? on, TimeWindow? window}) =>
      DailyHours(key, on: on ?? this.on, window: window ?? this.window);

  static SharedPreferencesAsync get _prefs => SharedPreferencesAsync();

  /// The saved setting, or [defaults] if never changed.
  static Future<DailyHours> load(DailyHours defaults) async {
    final raw = await _prefs.getString(defaults.key);
    if (raw == null) return defaults;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return defaults.copyWith(on: j['on'] as bool? ?? false, window: TimeWindow.fromJson(j['window']));
  }

  Future<void> save() => _prefs.setString(key, jsonEncode({'on': on, 'window': window.toJson()}));
}

/// When alarms shouldn't ring (the user is asleep). Checks still run (but
/// slower); an opening shows a silent notification and the alarm rings when
/// quiet hours end.
const kQuietHours = DailyHours('quiet_hours', window: TimeWindow(23 * 60, 7 * 60));

/// When theatres usually open new dates: checks run more often.
const kBusyHours = DailyHours('busy_hours', window: TimeWindow(10 * 60, 13 * 60));

/// How often to check, by time of day.
abstract final class CheckSchedule {
  static const normal = Duration(minutes: 20);

  /// Busy hours. Not lower: more page loads make BookMyShow's block page likelier.
  static const busy = Duration(minutes: 10);

  /// Quiet hours: alarms wait for morning anyway, so checking slowly costs nothing.
  static const night = Duration(minutes: 60);

  /// A period boundary closer than this isn't worth an extra check.
  static const _minGap = Duration(minutes: 5);

  static Duration intervalAt(DateTime t, {required DailyHours quiet, required DailyHours busyHours}) =>
      quiet.covers(t) ? night : (busyHours.covers(t) ? busy : normal);

  /// When to check next after a check at [now]: one interval later, or
  /// sooner if busy hours start or quiet hours end before then (so busy
  /// hours get their fast checks from the start, and an alarm held for the
  /// night rings right as quiet hours end).
  static DateTime nextAfter(DateTime now, {required DailyHours quiet, required DailyHours busyHours}) {
    var next = now.add(intervalAt(now, quiet: quiet, busyHours: busyHours));
    final boundaries = [
      if (busyHours.on) busyHours.window.from,
      if (quiet.on) quiet.window.until,
    ];
    for (final minute in boundaries) {
      final at = _nextOccurrence(now, minute);
      if (at.isBefore(next) && at.difference(now) >= _minGap) next = at;
    }
    return next;
  }

  static DateTime _nextOccurrence(DateTime now, DayMinutes minute) {
    final today = DateTime(now.year, now.month, now.day, minute ~/ 60, minute % 60);
    return today.isAfter(now) ? today : DateTime(now.year, now.month, now.day + 1, minute ~/ 60, minute % 60);
  }
}

/// Reads one theatre's show times out of a date page's text lines.
abstract final class Showtimes {
  static final _time = RegExp(r'^(\d{1,2}):(\d{2})\s*([AP]M)\b', caseSensitive: false);

  /// Show times listed after [theatreName], up to the next theatre. Empty if
  /// the theatre isn't on the page or the times couldn't be read.
  static List<DayMinutes> atTheatre(List<String> lines, String theatreName) {
    final name = theatreName.toLowerCase();
    final start = lines.indexWhere((l) => l.toLowerCase().contains(name));
    if (start < 0) return const [];
    final times = <DayMinutes>[];
    for (final line in lines.skip(start + 1).take(80)) {
      final t = parse(line);
      if (t != null) {
        if (!times.contains(t)) times.add(t);
      } else if (PageInfo.looksLikeTheatre(line)) {
        break; // the next theatre's block
      }
    }
    return times;
  }

  /// "07:30 PM" → 1170; null if the line doesn't start with a time.
  static DayMinutes? parse(String line) {
    final m = _time.firstMatch(line.trim());
    if (m == null) return null;
    final h = int.parse(m[1]!), min = int.parse(m[2]!);
    if (h < 1 || h > 12 || min > 59) return null;
    final pm = m[3]!.toUpperCase() == 'PM';
    return (h % 12 + (pm ? 12 : 0)) * 60 + min;
  }
}

const _monthNames = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

/// "20261223" → "23 DEC".
String dateKeyLabel(String dateKey) =>
    '${int.parse(dateKey.substring(6, 8))} ${_monthNames[int.parse(dateKey.substring(4, 6)) - 1]}';

/// DateTime → "yyyyMMdd".
String dateKeyOf(DateTime d) =>
    '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
