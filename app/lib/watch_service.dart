import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:wake_alarm/wake_alarm.dart';

import 'alert_notifier.dart';
import 'bms_page_reader.dart';
import 'watch_config.dart';
import 'watcher.dart';

/// The background service: keeps running when the app is closed, behind a
/// silent "notifyme is watching" notification.
///
/// Battery: the phone is NOT kept awake. A [WakeAlarm] wakes it every
/// [WatchConfig.checkEvery], the service runs the check, then releases the
/// wake lock so the phone can sleep again.
class WatchService {
  static const _config = kDuneAtBroadway;

  /// Message the screen sends to ask for a check right away.
  static const checkNowMessage = 'check_now';

  /// Test: a real check that pretends the next closed date just opened.
  static const simulateOpenMessage = 'simulate_open';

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
      notificationText: '${_config.label} at ${_config.theatreName}',
      // White silhouette for the status bar (see <meta-data> in AndroidManifest.xml).
      notificationIcon: const NotificationIcon(metaDataName: 'com.notifyme.service.NOTIFICATION_ICON'),
      callback: startWatchTask,
    );
    if (result is ServiceRequestSuccess) await WakeAlarm.start(_config.checkEvery);
    return result;
  }

  static Future<ServiceRequestResult> stop() async {
    await WakeAlarm.stop();
    return FlutterForegroundTask.stopService();
  }

  static void checkNow() => FlutterForegroundTask.sendDataToTask(checkNowMessage);

  static void simulateOpen() => FlutterForegroundTask.sendDataToTask(simulateOpenMessage);
}

/// Entry point of the background service. Must be a top-level function.
@pragma('vm:entry-point')
void startWatchTask() => FlutterForegroundTask.setTaskHandler(_WatchTaskHandler());

class _WatchTaskHandler extends TaskHandler {
  static final _every = WatchService._config.checkEvery;

  /// A check counts as due this long before its time, so the alarm's wake-up
  /// (which lands right around the due time) is never just missed.
  static const _earlyBy = Duration(minutes: 2);

  Watcher? _watcher;
  DateTime _nextDue = DateTime.now();
  bool _busy = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    final notifier = AlertNotifier();
    await notifier.init();
    final watcher = Watcher(
      config: WatchService._config,
      reader: BmsPageReader(),
      notifier: notifier,
      onChanged: (state) {
        FlutterForegroundTask.updateService(notificationText: state.summary);
        FlutterForegroundTask.sendDataToMain('updated');
      },
    );
    await watcher.load();
    _watcher = watcher;
    // After a phone restart, make sure the alarm is running too.
    if (starter == TaskStarter.system) await WakeAlarm.start(_every);
    await _runCheck(manual: true); // first check right away
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    if (DateTime.now().isAfter(_nextDue.subtract(_earlyBy))) _runCheck();
  }

  @override
  void onReceiveData(Object data) {
    if (data == WatchService.checkNowMessage) _runCheck(manual: true);
    if (data == WatchService.simulateOpenMessage) _runCheck(manual: true, simulateOpen: true);
  }

  Future<void> _runCheck({bool manual = false, bool simulateOpen = false}) async {
    final watcher = _watcher;
    // One check at a time: a tick during a check must not release the wake lock early.
    if (watcher == null || _busy) return;
    _busy = true;
    _nextDue = DateTime.now().add(_every);
    try {
      await watcher.setNextCheck(_nextDue);
      await watcher.runCheck(manual: manual, simulateOpen: simulateOpen);
    } finally {
      _busy = false;
      // Done: let the phone go back to sleep.
      await WakeAlarm.releaseWakeLock();
    }
  }

  /// Tapping the silent notification opens the app.
  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp('/');

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}
