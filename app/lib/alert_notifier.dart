import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// What the alarm is about. Carried in the notification so the alarm screen
/// can show it when the alarm opens the app.
class BookingAlarm {
  const BookingAlarm({
    required this.id,
    required this.watchId,
    required this.dateLabel,
    required this.movie,
    required this.theatre,
    required this.url,
    this.isTest = false,
  });

  final int id;

  /// Which watch it's for (the alarm screen uses that watch's look).
  final String watchId;

  /// e.g. "21 DEC"
  final String dateLabel;

  /// e.g. "Dune: Part Three (IMAX)"
  final String movie;
  final String theatre;

  /// The BookMyShow page for the opened date.
  final String url;

  /// From the "Test alarm" button, not a real opening.
  final bool isTest;

  /// Notification id: stable per watch and date, so the same opening never
  /// shows twice and Stop can cancel it.
  static int idFor(String watchId, String dateKey) {
    // Own hash: String.hashCode isn't guaranteed to be the same across runs.
    var h = 0;
    for (final c in watchId.codeUnits) {
      h = (h * 31 + c) & 0x7FFF;
    }
    return h * 10000 + int.parse(dateKey.substring(4)); // …MMdd
  }

  String get title => '${isTest ? '🧪 TEST: ' : '🎬 '}$dateLabel is open!';
  String get body => '$movie at $theatre. Book now!';

  String toPayload() => jsonEncode({
        'id': id,
        'watchId': watchId,
        'dateLabel': dateLabel,
        'movie': movie,
        'theatre': theatre,
        'url': url,
        'isTest': isTest,
      });

  static BookingAlarm? fromPayload(String? payload) {
    if (payload == null) return null;
    try {
      final j = jsonDecode(payload) as Map<String, dynamic>;
      return BookingAlarm(
        id: j['id'] as int,
        watchId: j['watchId'] as String? ?? '',
        dateLabel: j['dateLabel'] as String,
        movie: j['movie'] as String,
        theatre: j['theatre'] as String,
        url: j['url'] as String,
        isTest: j['isTest'] as bool? ?? false,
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
          android: AndroidInitializationSettings('@drawable/ic_notification'),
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

  /// A date opened: rings like an alarm ([ring]) or shows a loud normal
  /// notification. Tapping either opens the booking screen.
  Future<void> showBooking(BookingAlarm alarm, {required bool ring}) => ring
      ? showAlarm(alarm)
      : plugin.show(
          id: alarm.id,
          title: alarm.title,
          body: alarm.body,
          payload: alarm.toPayload(),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'booking_open',
              'Booking open',
              channelDescription: 'A watched date opened (watches set to notification)',
              importance: Importance.max,
              priority: Priority.high,
              category: AndroidNotificationCategory.event,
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
