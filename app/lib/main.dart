import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'alarm_screen.dart';
import 'alert_notifier.dart';
import 'watch_screen.dart';
import 'watch_service.dart';

final _navigator = GlobalKey<NavigatorState>();
final _notifier = AlertNotifier();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  WatchService.init();
  await _notifier.init(onTap: _onNotificationTap);

  runApp(MaterialApp(
    title: 'notifyme',
    navigatorKey: _navigator,
    theme: ThemeData(colorSchemeSeed: const Color(0xFFEB4E62)),
    home: const WatchScreen(),
  ));

  // The alarm opened the app (e.g. over the lock screen): show the alarm screen.
  final launch = await _notifier.plugin.getNotificationAppLaunchDetails();
  if (launch?.didNotificationLaunchApp ?? false) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _showAlarm(launch!.notificationResponse));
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
  _navigator.currentState?.push(MaterialPageRoute<void>(
    builder: (_) => AlarmScreen(alarm: alarm, notifier: _notifier),
  ));
}
