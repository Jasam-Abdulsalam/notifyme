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

/// Everything the screens show about one watch. The background service
/// writes it after every change; the screens read it. Saved on the phone per
/// watch id, so it survives the app being closed.
class WatchState {
  WatchState(this.watchId);

  final String watchId;
  WatchStatus status = WatchStatus.waiting;
  String? stopReason;
  DateTime? lastCheck;
  DateTime? nextCheck;
  List<DateCell> dates = [];
  List<LogEntry> log = [];

  List<DateCell> get openDates => dates.where((d) => d.open).toList();

  /// "Open up to 20 DEC", or why it isn't.
  String get datesSummary {
    if (status == WatchStatus.stopped) return 'Paused: check BookMyShow yourself';
    if (lastCheck == null) return 'Waiting for the first check';
    final open = openDates;
    return open.isEmpty ? 'No dates open yet' : 'Open up to ${open.last.shortLabel}';
  }

  // Not cached, so the screen and the background service always see each other's writes.
  static SharedPreferencesAsync get _prefs => SharedPreferencesAsync();
  static String keyFor(String watchId) => 'watch_state:$watchId';

  static Future<WatchState> load(String watchId) async {
    final raw = await _prefs.getString(keyFor(watchId));
    final s = WatchState(watchId);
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
        keyFor(watchId),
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
