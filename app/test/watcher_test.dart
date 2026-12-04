import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notifyme/alert_notifier.dart';
import 'package:notifyme/bms_page_reader.dart';
import 'package:notifyme/watch_config.dart';
import 'package:notifyme/watcher.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Serves made-up pages instead of loading BookMyShow.
class FakeReader implements BmsPageReader {
  /// Date keys open in the date strip (others among 16–22 Dec are closed).
  Set<String> open = {'20261216', '20261217', '20261218', '20261219', '20261220'};

  /// Date pages that list the theatre.
  Set<String> theatreOn = {'20261216', '20261217', '20261218', '20261219', '20261220'};

  @override
  Future<PageSnapshot> load(Uri url, {required String theatreName}) async {
    final date = url.pathSegments.last;
    return PageSnapshot(
      url: url.toString(),
      blocked: false,
      theatreFound: theatreOn.contains(date),
      dates: [
        for (var d = 16; d <= 22; d++)
          DateCell(dateKey: '202612$d', label: 'XXX $d DEC', open: open.contains('202612$d')),
      ],
    );
  }
}

/// Records alarms instead of showing them.
class FakeNotifier implements AlertNotifier {
  final alarms = <BookingAlarm>[];

  /// Whether each alert in [alarms] rang (alarm style) or was a notification.
  final rang = <bool>[];

  @override
  Future<void> showBooking(BookingAlarm alarm, {required bool ring}) async {
    alarms.add(alarm);
    rang.add(ring);
  }

  @override
  Future<void> show(String title, String body) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  FlutterLocalNotificationsPlugin get plugin => throw UnimplementedError();
}

void main() {
  late FakeReader reader;
  late FakeNotifier notifier;

  final dec21 = BookingAlarm.idFor(kDuneAtBroadway.id, '20261221');

  Future<Watcher> newWatcher([WatchConfig config = kDuneAtBroadway]) async {
    final w = Watcher(config: config, reader: reader, notifier: notifier, onChanged: (_) {});
    await w.load();
    return w;
  }

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    reader = FakeReader();
    notifier = FakeNotifier();
  });

  test('first check only records what is already open', () async {
    final w = await newWatcher();
    await w.runCheck(manual: true);
    expect(notifier.alarms, isEmpty);
  });

  test('rings when a new date opens at the theatre, once', () async {
    final w = await newWatcher();
    await w.runCheck(manual: true);

    reader.open.add('20261221');
    reader.theatreOn.add('20261221');
    await w.runCheck();
    expect(notifier.alarms.map((a) => a.id), [dec21]);

    await w.runCheck(); // still open: no second alarm
    expect(notifier.alarms, hasLength(1));
  });

  test('waits while the date is open in the city but not at the theatre', () async {
    final w = await newWatcher();
    await w.runCheck(manual: true);

    reader.open.add('20261221');
    await w.runCheck();
    expect(notifier.alarms, isEmpty);

    reader.theatreOn.add('20261221');
    await w.runCheck();
    expect(notifier.alarms.map((a) => a.id), [dec21]);
  });

  test('simulation rings a TEST alarm and does not block the real one', () async {
    final w = await newWatcher();
    await w.runCheck(manual: true, simulateOpen: true);
    expect(notifier.alarms.single.title, contains('TEST'));
    expect(notifier.alarms.single.id, dec21); // first closed date

    reader.open.add('20261221');
    reader.theatreOn.add('20261221');
    await w.runCheck();
    expect(notifier.alarms, hasLength(2));
    expect(notifier.alarms.last.title, isNot(contains('TEST')));
  });

  test('remembers seen dates across restarts', () async {
    await (await newWatcher()).runCheck(manual: true);
    final restarted = await newWatcher();
    await restarted.runCheck();
    expect(notifier.alarms, isEmpty);
  });

  test('alert style: alarm rings, notification does not', () async {
    final alarm = await newWatcher();
    final quiet = await newWatcher(
      kDuneAtBroadway.copyWith(alertStyle: AlertStyle.notification).withId('quiet'),
    );
    await alarm.runCheck(manual: true);
    await quiet.runCheck(manual: true);

    reader.open.add('20261221');
    reader.theatreOn.add('20261221');
    await alarm.runCheck();
    await quiet.runCheck();
    expect(notifier.rang, [true, false]);
    expect(notifier.alarms.map((a) => a.watchId), [kDuneAtBroadway.id, 'quiet']);
    expect(notifier.alarms.first.id, isNot(notifier.alarms.last.id));
  });

  test('watches keep separate seen dates', () async {
    await (await newWatcher()).runCheck(manual: true);
    reader.open.add('20261221');
    reader.theatreOn.add('20261221');
    // A new watch takes its own baseline instead of alerting for 21 Dec.
    await (await newWatcher(kDuneAtBroadway.withId('other'))).runCheck(manual: true);
    expect(notifier.alarms, isEmpty);
  });
}

extension on WatchConfig {
  WatchConfig withId(String id) => WatchConfig.fromJson({...toJson(), 'id': id});
}
