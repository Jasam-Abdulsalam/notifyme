import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'alarm_screen.dart';
import 'alert_notifier.dart';
import 'splash_screen.dart';
import 'home_screen.dart';
import 'theme/app_theme.dart';
import 'theme/movie_theme.dart';
import 'watch_service.dart';
import 'watch_store.dart';

final _navigator = GlobalKey<NavigatorState>();
final _notifier = AlertNotifier();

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

  const home = HomeScreen();
  runApp(MaterialApp(
    title: 'notifyme',
    debugShowCheckedModeBanner: false,
    navigatorKey: _navigator,
    // The app's own look is the movie-neutral brand; each watch's screens use its own.
    theme: buildAppTheme(kCinemaTheme),
    home: launchedByAlarm ? home : const SplashScreen(next: home),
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

Future<void> _showAlarm(NotificationResponse? response) async {
  final alarm = BookingAlarm.fromPayload(response?.payload);
  if (alarm == null) return; // a normal notification: just open the app
  await WatchStore.dropHeldAlarm(alarm.watchId, alarm.id);
  // In the watch's own look (the brand look if the watch was removed since).
  final theme = (await WatchStore.find(alarm.watchId))?.theme ?? kCinemaTheme;
  _navigator.currentState?.push(PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 400),
    pageBuilder: (_, _, _) => Theme(
      data: buildAppTheme(theme),
      child: AlarmScreen(alarm: alarm, notifier: _notifier),
    ),
    transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
  ));
}
