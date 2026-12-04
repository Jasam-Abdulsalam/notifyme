import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'alarm_screen.dart';
import 'alert_notifier.dart';
import 'splash_screen.dart';
import 'theme/app_theme.dart';
import 'watch_config.dart';
import 'watch_screen.dart';
import 'watch_service.dart';

final _navigator = GlobalKey<NavigatorState>();
final _notifier = AlertNotifier();

const _config = kDuneAtBroadway;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  WatchService.init();
  await _notifier.init(onTap: _onNotificationTap);

  // Light status-bar icons on the dark theme.
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
  ));
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // If the alarm opened the app, skip the intro and go straight to the alarm.
  final launch = await _notifier.plugin.getNotificationAppLaunchDetails();
  final launchedByAlarm = (launch?.didNotificationLaunchApp ?? false) &&
      BookingAlarm.fromPayload(launch!.notificationResponse?.payload) != null;

  const watch = WatchScreen(config: _config);
  runApp(MaterialApp(
    title: 'notifyme',
    debugShowCheckedModeBanner: false,
    navigatorKey: _navigator,
    theme: buildAppTheme(_config.theme),
    home: launchedByAlarm ? watch : const SplashScreen(next: watch),
  ));

  if (launchedByAlarm) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _showAlarm(launch.notificationResponse));
  }
}

/// The alarm fired or was tapped while the app was already running.
void _onNotificationTap(NotificationResponse response) {
  if (response.actionId == AlertNotifier.stopActionId) return; // "Stop": nothing to show
  _showAlarm(response);
}

void _showAlarm(NotificationResponse? response) {
  final alarm = BookingAlarm.fromPayload(response?.payload);
  if (alarm == null) return; // a normal notification: just open the app
  _navigator.currentState?.push(PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 400),
    pageBuilder: (_, _, _) => AlarmScreen(alarm: alarm, notifier: _notifier),
    transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
  ));
}
