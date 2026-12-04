import 'package:flutter/services.dart';

/// An Android alarm that wakes the phone every [start] interval and keeps it
/// awake just long enough for a check (until [releaseWakeLock], or at most
/// 10 minutes). Between alarms the phone can sleep normally.
///
/// Works from any isolate, including a background service's.
class WakeAlarm {
  static const _channel = MethodChannel('wake_alarm');

  /// Schedules the repeating alarm. Survives phone restarts until [stop].
  static Future<void> start(Duration every) =>
      _channel.invokeMethod('start', {'intervalMs': every.inMilliseconds});

  /// Moves the next wake-up to [at] (e.g. sooner in busy hours). Until the
  /// next call, the alarm after that falls back to the [start] interval.
  static Future<void> scheduleAt(DateTime at) =>
      _channel.invokeMethod('scheduleAt', {'atMs': at.millisecondsSinceEpoch});

  static Future<void> stop() => _channel.invokeMethod('stop');

  /// Call when the check is done, so the phone can go back to sleep.
  static Future<void> releaseWakeLock() => _channel.invokeMethod('release');

  /// Android 12+ needs the "Alarms & reminders" permission for on-time
  /// alarms. Without it alarms still run, but Android may delay them.
  static Future<bool> canScheduleExact() async =>
      await _channel.invokeMethod<bool>('canScheduleExact') ?? false;

  /// Opens the "Alarms & reminders" setting for this app.
  static Future<void> openExactAlarmSettings() => _channel.invokeMethod('openExactAlarmSettings');
}
