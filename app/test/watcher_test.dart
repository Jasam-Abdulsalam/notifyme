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

  @override
  Future<void> showAlarm(BookingAlarm alarm) async => alarms.add(alarm);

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

  Future<Watcher> newWatcher() async {
    final w = Watcher(config: kDuneAtBroadway, reader: reader, notifier: notifier, onChanged: (_) {});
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
    expect(notifier.alarms.map((a) => a.id), [1221]);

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
    expect(notifier.alarms.map((a) => a.id), [1221]);
  });

  test('simulation rings a TEST alarm and does not block the real one', () async {
    final w = await newWatcher();
    await w.runCheck(manual: true, simulateOpen: true);
    expect(notifier.alarms.single.title, contains('TEST'));
    expect(notifier.alarms.single.id, 1221); // first closed date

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
}
