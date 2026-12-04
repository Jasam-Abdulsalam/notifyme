import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// What the alarm is about. Carried in the notification so the alarm screen
/// can show it when the alarm opens the app.
class BookingAlarm {
  const BookingAlarm({required this.id, required this.title, required this.body, required this.url});

  final int id;
  final String title;
  final String body;

  /// The BookMyShow page for the opened date.
  final String url;

  String toPayload() => jsonEncode({'id': id, 'title': title, 'body': body, 'url': url});

  static BookingAlarm? fromPayload(String? payload) {
    if (payload == null) return null;
    try {
      final j = jsonDecode(payload) as Map<String, dynamic>;
      return BookingAlarm(
        id: j['id'] as int,
        title: j['title'] as String,
        body: j['body'] as String,
        url: j['url'] as String,
      );
    } catch (_) {
      return null; // not an alarm notification
    }
  }
}

/// The "Stop" button's notification action; no Dart work needed, Android
/// removes the notification (which stops the sound).
@pragma('vm:entry-point')
void onBackgroundNotificationAction(NotificationResponse response) {}

/// Shows notifications (Android). Works from the background service too.
/// Permissions are asked for by [WatchService.requestPermissions].
class AlertNotifier {
  static const stopActionId = 'stop';

  final plugin = FlutterLocalNotificationsPlugin();

  /// [onTap] runs in the app (not the background service) when the user taps
  /// a notification, or when an alarm opens the app over the lock screen.
  Future<void> init({void Function(NotificationResponse)? onTap}) => plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
        onDidReceiveNotificationResponse: onTap,
        onDidReceiveBackgroundNotificationResponse: onBackgroundNotificationAction,
      );

  /// Rings like an alarm clock: alarm sound on the alarm volume (plays even
  /// on silent), repeats until stopped, and opens the alarm screen over the
  /// lock screen.
  Future<void> showAlarm(BookingAlarm alarm) => plugin.show(
        id: alarm.id,
        title: alarm.title,
        body: alarm.body,
        payload: alarm.toPayload(),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            // Android fixes a channel's sound when it's created: use a new id to change it.
            'booking_alarm_v1',
            'Booking alarm',
            channelDescription: 'Rings like an alarm when a watched date opens',
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.alarm,
            fullScreenIntent: true,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            sound: const UriAndroidNotificationSound('content://settings/system/alarm_alert'),
            enableVibration: true,
            // FLAG_INSISTENT: keep ringing until the notification is removed.
            additionalFlags: Int32List.fromList([4]),
            ongoing: true, // can't be swiped away by accident: use Stop
            visibility: NotificationVisibility.public,
            actions: const [
              AndroidNotificationAction(stopActionId, 'Stop', cancelNotification: true),
            ],
          ),
        ),
      );

  /// Ordinary notification, for problems (checks failing, stopped).
  Future<void> show(String title, String body) => plugin.show(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000 % 100000,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'booking_alerts',
            'Problems',
            channelDescription: 'When checking stops or keeps failing',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );

  Future<void> stopAlarm(int id) => plugin.cancel(id: id);
}
