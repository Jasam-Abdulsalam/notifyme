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

/// When alarms shouldn't ring (the user is asleep). Checks still run; an
/// opening shows a silent notification and the alarm rings when quiet hours
/// end. One setting for the whole app.
class QuietHours {
  const QuietHours({this.on = false, this.window = const TimeWindow(23 * 60, 7 * 60)});
  final bool on;

  /// Quiet from [TimeWindow.from] until (not including) [TimeWindow.until].
  final TimeWindow window;

  bool isQuiet(DateTime now) {
    if (!on) return false;
    final m = minutesOf(now);
    final w = window;
    return w.from <= w.until ? m >= w.from && m < w.until : m >= w.from || m < w.until;
  }

  QuietHours copyWith({bool? on, TimeWindow? window}) => QuietHours(on: on ?? this.on, window: window ?? this.window);

  static SharedPreferencesAsync get _prefs => SharedPreferencesAsync();
  static const _key = 'quiet_hours';

  static Future<QuietHours> load() async {
    final raw = await _prefs.getString(_key);
    if (raw == null) return const QuietHours();
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return QuietHours(on: j['on'] as bool? ?? false, window: TimeWindow.fromJson(j['window']) ?? const QuietHours().window);
  }

  Future<void> save() => _prefs.setString(_key, jsonEncode({'on': on, 'window': window.toJson()}));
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
