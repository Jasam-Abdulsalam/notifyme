import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notifyme/alert_notifier.dart';
import 'package:notifyme/bms_page_reader.dart';
import 'package:notifyme/filters.dart';
import 'package:notifyme/watch_config.dart';
import 'package:notifyme/watcher.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Serves made-up pages instead of loading BookMyShow.
class FakeReader implements BmsPageReader {
  /// Date keys open in the date strip (others among 16–24 Dec are closed).
  Set<String> open = {'20261216', '20261217', '20261218', '20261219', '20261220'};

  /// Show times (minutes after midnight) at the theatre, by date.
  Map<String, List<int>> times = {};

  /// Date pages that list the theatre.
  Set<String> theatreOn = {'20261216', '20261217', '20261218', '20261219', '20261220'};

  @override
  Future<PageSnapshot> load(Uri url, {required String theatreName}) async {
    final date = url.pathSegments.last;
    return PageSnapshot(
      url: url.toString(),
      blocked: false,
      theatreFound: theatreOn.contains(date),
      showtimes: times[date] ?? const [],
      dates: [
        for (var d = 16; d <= 24; d++)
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

  /// Whether each alert in [alarms] was a silent quiet-hours notification.
  final quiet = <bool>[];

  @override
  Future<void> showBooking(BookingAlarm alarm, {bool quiet = false}) async {
    alarms.add(alarm);
    rang.add(alarm.rings && !quiet);
    this.quiet.add(quiet);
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

  var now = DateTime(2026, 12, 10, 14); // 2 PM

  Future<Watcher> newWatcher([WatchConfig config = kDuneAtBroadway]) async {
    final w = Watcher(config: config, reader: reader, notifier: notifier, onChanged: (_) {}, clock: () => now);
    await w.load();
    return w;
  }

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    reader = FakeReader();
    notifier = FakeNotifier();
    now = DateTime(2026, 12, 10, 14);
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

  group('filters (want 23 Dec, a show 6 PM to 10:59 PM)', () {
    final mine = kDuneAtBroadway.copyWith(
      onlyDates: ['20261223'],
      showsBetween: () => const TimeWindow(18 * 60, 22 * 60 + 59),
    );

    void opens(String date, List<int> times) {
      reader.open.add(date);
      reader.theatreOn.add(date);
      reader.times[date] = times;
    }

    test('other dates do not alert', () async {
      final w = await newWatcher(mine);
      await w.runCheck(manual: true);
      opens('20261221', [19 * 60]); // 7 PM on the 21st
      await w.runCheck();
      expect(notifier.alarms, isEmpty);
    });

    test('waits for a show in the window, then alerts with those times', () async {
      final w = await newWatcher(mine);
      await w.runCheck(manual: true);

      opens('20261223', [10 * 60, 23 * 60 + 15]); // 10 AM and 11:15 PM only
      await w.runCheck();
      expect(notifier.alarms, isEmpty);

      reader.times['20261223'] = [10 * 60, 19 * 60 + 30, 23 * 60 + 15]; // 7:30 PM added
      await w.runCheck();
      expect(notifier.alarms.single.times, ['7:30 PM']);

      await w.runCheck();
      expect(notifier.alarms, hasLength(1)); // once
    });

    test('a chosen date already open when watching starts still alerts', () async {
      opens('20261223', [19 * 60]);
      final w = await newWatcher(mine);
      await w.runCheck(manual: true);
      expect(notifier.alarms.single.dateLabel, '23 DEC');
    });

    test('choosing a date later looks at it again', () async {
      opens('20261223', [19 * 60]);
      final w = await newWatcher();
      await w.runCheck(manual: true); // 23 Dec is just "already open"
      expect(notifier.alarms, isEmpty);

      w.config = mine;
      await w.runCheck();
      expect(notifier.alarms.single.dateLabel, '23 DEC');
    });

    test('alerts anyway if the show times could not be read', () async {
      final w = await newWatcher(mine);
      await w.runCheck(manual: true);
      opens('20261223', const []);
      await w.runCheck();
      expect(notifier.alarms, hasLength(1));
    });
  });

  group('quiet hours (11 PM to 7 AM)', () {
    Future<void> quietOn() => kQuietHours.copyWith(on: true).save();

    test('silent at night, then rings when quiet hours end', () async {
      await quietOn();
      final w = await newWatcher();
      await w.runCheck(manual: true);

      now = DateTime(2026, 12, 11, 2); // 2 AM
      reader.open.add('20261221');
      reader.theatreOn.add('20261221');
      await w.runCheck();
      expect(notifier.quiet, [true]);

      await w.ringHeldAlarms(); // still night: nothing
      expect(notifier.alarms, hasLength(1));

      now = DateTime(2026, 12, 11, 7, 5);
      await w.ringHeldAlarms();
      expect(notifier.rang, [false, true]);

      await w.ringHeldAlarms(); // only once
      expect(notifier.alarms, hasLength(2));
    });

    test('a test alert ignores quiet hours', () async {
      await quietOn();
      now = DateTime(2026, 12, 11, 2);
      final w = await newWatcher();
      await w.runCheck(manual: true, simulateOpen: true);
      expect(notifier.rang, [true]);
    });
  });

  test('time window across midnight and show time parsing', () {
    const late = TimeWindow(22 * 60, 2 * 60);
    expect(late.contains(23 * 60), isTrue);
    expect(late.contains(60), isTrue);
    expect(late.contains(12 * 60), isFalse);
    expect(Showtimes.parse('07:30 PM'), 19 * 60 + 30);
    expect(Showtimes.parse('12:05 AM'), 5);
    expect(Showtimes.parse('12:30 PM'), 12 * 60 + 30);
    expect(Showtimes.parse('Book tickets'), isNull);
    expect(
      Showtimes.atTheatre(
        ['Broadway Cinemas: Coimbatore', 'IMAX 2D', '10:30 AM', '07:30 PM', 'KG Cinemas: RS Puram', '09:00 PM'],
        'Broadway Cinemas',
      ),
      [10 * 60 + 30, 19 * 60 + 30],
    );
  });
}

extension on WatchConfig {
  WatchConfig withId(String id) => WatchConfig.fromJson({...toJson(), 'id': id});
}
