import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'bms_page_reader.dart';

enum WatchStatus { checking, waiting, stopped }

class LogEntry {
  LogEntry(this.message, [DateTime? time]) : time = time ?? DateTime.now();
  final DateTime time;
  final String message;

  Map<String, dynamic> toJson() => {'t': time.toIso8601String(), 'm': message};
  factory LogEntry.fromJson(Map<String, dynamic> j) =>
      LogEntry(j['m'] as String, DateTime.parse(j['t'] as String));
}

/// Everything the screen shows. The background service writes it after
/// every change; the screen reads it. Saved on the phone, so it survives
/// the app being closed.
class WatchState {
  WatchStatus status = WatchStatus.waiting;
  String? stopReason;
  DateTime? lastCheck;
  DateTime? nextCheck;
  List<DateCell> dates = [];
  List<LogEntry> log = [];

  /// One line for the silent "watching" notification.
  String get summary {
    if (status == WatchStatus.stopped) return 'Stopped: open the app';
    final open = dates.where((d) => d.open).toList();
    final upTo = open.isEmpty ? '' : ' · open up to ${open.last.shortLabel}';
    return lastCheck == null ? 'Starting…' : 'Last check ${formatTime(lastCheck!)}$upTo';
  }

  // Not cached, so the screen and the background service always see each other's writes.
  static SharedPreferencesAsync get _prefs => SharedPreferencesAsync();
  static const _key = 'watch_state';

  static Future<WatchState> load() async {
    final raw = await _prefs.getString(_key);
    final s = WatchState();
    if (raw == null) return s;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return s
      ..status = WatchStatus.values.byName(j['status'] as String)
      ..stopReason = j['stopReason'] as String?
      ..lastCheck = _date(j['lastCheck'])
      ..nextCheck = _date(j['nextCheck'])
      ..dates = [for (final d in j['dates'] as List) DateCell.fromJson(d as Map<String, dynamic>)]
      ..log = [for (final e in j['log'] as List) LogEntry.fromJson(e as Map<String, dynamic>)];
  }

  Future<void> save() => _prefs.setString(
        _key,
        jsonEncode({
          'status': status.name,
          'stopReason': stopReason,
          'lastCheck': lastCheck?.toIso8601String(),
          'nextCheck': nextCheck?.toIso8601String(),
          'dates': [for (final d in dates) d.toJson()],
          'log': [for (final e in log) e.toJson()],
        }),
      );

  static DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);
}

/// Always shown in phone time: the background service's timestamps are UTC.
String formatTime(DateTime time) {
  final t = time.toLocal();
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}
