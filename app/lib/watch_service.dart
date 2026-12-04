import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:wake_alarm/wake_alarm.dart';

import 'alert_notifier.dart';
import 'bms_page_reader.dart';
import 'filters.dart';
import 'watch_state.dart';
import 'watch_store.dart';
import 'watcher.dart';

/// The background service: keeps running when the app is closed, behind a
/// silent "notifyme is watching" notification, and checks every saved watch.
///
/// Battery: the phone is NOT kept awake. A [WakeAlarm] wakes it for each
/// check (timed by [CheckSchedule]: faster in busy hours, slower in quiet
/// hours), the service checks the watches one after another, then releases
/// the wake lock so the phone can sleep again.
class WatchService {
  /// The normal interval; also the alarm's fallback if the service never
  /// sets the next time itself.
  static const checkEvery = CheckSchedule.normal;

  /// How often the service looks at the clock. Cheap: it only compares times.
  /// While the phone sleeps these ticks pause; the alarm wakes it in time.
  static const _tick = Duration(seconds: 30);

  /// Call once at app start, before using anything else here.
  static void init() {
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'watching',
        channelName: 'Watching (silent)',
        channelDescription: 'Shown while notifyme checks in the background',
        // Silent: no sound, no popup, tucked at the bottom of the shade.
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(showNotification: false),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(_tick.inMilliseconds),
        autoRunOnBoot: true, // keep watching after the phone restarts
        autoRunOnMyPackageReplaced: true,
        // The alarm keeps the phone awake only during checks.
        allowWakeLock: false,
        allowWifiLock: false,
      ),
    );
  }

  /// Notifications (for alerts), full-screen alarms (so the alarm shows over
  /// the lock screen), no battery optimisation (so Android doesn't stop the
  /// service or cut its internet while idle), and "Alarms & reminders" (so
  /// checks wake the phone on time).
  static Future<void> requestPermissions() async {
    if (await FlutterForegroundTask.checkNotificationPermission() != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
    // Android 14+: opens settings only if not already allowed.
    await FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestFullScreenIntentPermission();
    if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }
    if (!await WakeAlarm.canScheduleExact()) {
      await WakeAlarm.openExactAlarmSettings();
    }
  }

  static Future<bool> get isRunning => FlutterForegroundTask.isRunningService;

  static Future<ServiceRequestResult> start() async {
    await requestPermissions();
    final result = await FlutterForegroundTask.startService(
      serviceId: 300,
      serviceTypes: [ForegroundServiceTypes.specialUse],
      notificationTitle: 'notifyme is watching',
      notificationText: 'Starting…',
      // White silhouette for the status bar (see <meta-data> in AndroidManifest.xml).
      notificationIcon: const NotificationIcon(metaDataName: 'com.notifyme.service.NOTIFICATION_ICON'),
      callback: startWatchTask,
    );
    if (result is ServiceRequestSuccess) await WakeAlarm.start(checkEvery);
    return result;
  }

  static Future<ServiceRequestResult> stop() async {
    await WakeAlarm.stop();
    return FlutterForegroundTask.stopService();
  }

  /// Check one watch now, or all of them when [watchId] is null.
  static void checkNow([String? watchId]) => _send(_Command.check, watchId);

  /// Test: a real check of [watchId] that pretends the next closed date opened.
  static void simulateOpen(String watchId) => _send(_Command.simulate, watchId);

  /// Tell the service the watch list changed (added, removed or edited).
  /// A newly added watch gets checked straight away.
  static void watchesChanged() => _send(_Command.reload, null);

  /// Busy or quiet hours changed: re-time the next check.
  static void scheduleChanged() => _send(_Command.reschedule, null);

  static void _send(_Command command, String? watchId) =>
      FlutterForegroundTask.sendDataToTask({'cmd': command.name, 'id': watchId});
}

enum _Command { check, simulate, reload, reschedule }

/// Entry point of the background service. Must be a top-level function.
@pragma('vm:entry-point')
void startWatchTask() => FlutterForegroundTask.setTaskHandler(_WatchTaskHandler());

class _WatchTaskHandler extends TaskHandler {
  static const _every = WatchService.checkEvery;

  /// A check counts as due this long before its time, so the alarm's wake-up
  /// (which lands right around the due time) is never just missed.
  static const _earlyBy = Duration(minutes: 2);

  final _reader = BmsPageReader();
  final _notifier = AlertNotifier();

  /// One Watcher per saved watch, by watch id.
  final _watchers = <String, Watcher>{};
  DateTime _nextDue = DateTime.now();
  DateTime? _lastRound;

  /// One round of checks at a time: a tick during a round must not start
  /// another, or release the wake lock early.
  bool _busy = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await _notifier.init();
    // After a phone restart, make sure the alarm is running too.
    if (starter == TaskStarter.system) await WakeAlarm.start(_every);
    await _runRound(manual: true); // first checks right away
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    if (DateTime.now().isAfter(_nextDue.subtract(_earlyBy))) _runRound();
  }

  @override
  void onReceiveData(Object data) {
    if (data is! Map) return;
    final id = data['id'] as String?;
    switch (_Command.values.asNameMap()[data['cmd']]) {
      case _Command.check:
        _runRound(manual: true, onlyId: id, keepSchedule: id != null);
      case _Command.simulate:
        if (id != null) _runRound(manual: true, onlyId: id, simulateOpen: true, keepSchedule: true);
      case _Command.reload:
        _reload();
      case _Command.reschedule:
        _reschedule();
      case null:
        break;
    }
  }

  /// The next check time after [from], per the busy and quiet hours settings.
  Future<DateTime> _nextCheckAfter(DateTime from) async => CheckSchedule.nextAfter(
        from,
        quiet: await DailyHours.load(kQuietHours),
        busyHours: await DailyHours.load(kBusyHours),
      );

  Future<void> _reschedule() async {
    _nextDue = await _nextCheckAfter(_lastRound ?? DateTime.now());
    // Already due (e.g. busy hours shortened the wait): the next tick runs it.
    await WakeAlarm.scheduleAt(_nextDue.isAfter(DateTime.now()) ? _nextDue : DateTime.now().add(const Duration(minutes: 1)));
    for (final watcher in _watchers.values) {
      await watcher.setNextCheck(_nextDue);
    }
    _publish();
  }

  Future<void> _reload() async {
    final added = await _syncWatchers();
    _publish();
    for (final newId in added) {
      await _runRound(manual: true, onlyId: newId, keepSchedule: true);
    }
  }

  /// Makes [_watchers] match the saved list. Returns ids of new watches.
  Future<List<String>> _syncWatchers() async {
    final saved = await WatchStore.load();
    _watchers.removeWhere((id, _) => !saved.any((w) => w.id == id));
    final added = <String>[];
    for (final config in saved) {
      final existing = _watchers[config.id];
      if (existing != null) {
        existing.config = config; // picks up edits like alert style
        continue;
      }
      final watcher = Watcher(config: config, reader: _reader, notifier: _notifier, onChanged: (_) => _publish());
      await watcher.load();
      await watcher.setNextCheck(_nextDue);
      _watchers[config.id] = watcher;
      added.add(config.id);
    }
    return added;
  }

  /// Checks the watches one after another ([onlyId]: just that one).
  /// [keepSchedule]: a one-off check that doesn't move the next round.
  Future<void> _runRound({
    bool manual = false,
    String? onlyId,
    bool simulateOpen = false,
    bool keepSchedule = false,
  }) async {
    if (_busy) return;
    _busy = true;
    try {
      if (!keepSchedule) {
        await _syncWatchers();
        _lastRound = DateTime.now();
        _nextDue = await _nextCheckAfter(_lastRound!);
        // Replaces the alarm's fallback (one normal interval) with the real time.
        await WakeAlarm.scheduleAt(_nextDue);
        for (final watcher in _watchers.values) {
          await watcher.setNextCheck(_nextDue);
        }
      }
      for (final watcher in [..._watchers.values]) {
        if (onlyId != null && watcher.config.id != onlyId) continue;
        await watcher.ringHeldAlarms(); // quiet hours may have ended
        await watcher.runCheck(manual: manual, simulateOpen: simulateOpen);
      }
    } finally {
      _busy = false;
      _publish();
      // Done: let the phone go back to sleep.
      await WakeAlarm.releaseWakeLock();
    }
  }

  /// Updates the silent notification and tells the screens to refresh.
  void _publish() {
    final states = [for (final w in _watchers.values) w.state];
    FlutterForegroundTask.updateService(notificationText: _summary(states));
    FlutterForegroundTask.sendDataToMain('updated');
  }

  String _summary(List<WatchState> states) {
    if (states.isEmpty) return 'No watches yet: add one in the app';
    final paused = states.where((s) => s.status == WatchStatus.stopped).length;
    final count = states.length == 1 ? '1 watch' : '${states.length} watches';
    final last = _lastRound == null ? '' : ' · last check ${formatTime(_lastRound!)}';
    return paused > 0 ? '$count · $paused paused: open the app' : '$count$last';
  }

  /// Tapping the silent notification opens the app.
  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp('/');

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}
