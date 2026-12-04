import 'package:flutter_test/flutter_test.dart';
import 'package:notifyme/page_info.dart';
import 'package:notifyme/watch_config.dart';
import 'package:notifyme/watch_state.dart';
import 'package:notifyme/watch_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  group('WatchStore', () {
    test('a fresh install starts with no watches', () async {
      expect(await WatchStore.load(), isEmpty);
    });

    test('an install from before multi-watch keeps its Dune watch and history', () async {
      final prefs = SharedPreferencesAsync();
      await prefs.setString('watch_state', '{"status":"waiting","dates":[],"log":[]}');
      await prefs.setStringList('seen_open_dates', ['20261220']);

      final watches = await WatchStore.load();
      expect(watches.single.id, kDuneAtBroadway.id);
      expect(await prefs.getStringList(WatchStore.seenKeyFor(kDuneAtBroadway.id)), ['20261220']);
      expect(await prefs.getString(WatchState.keyFor(kDuneAtBroadway.id)), isNotNull);
      expect(await prefs.getString('watch_state'), isNull);

      // Runs once: later loads read the saved list.
      expect(await WatchStore.load(), hasLength(1));
    });

    test('add, update and remove (with its saved data)', () async {
      final prefs = SharedPreferencesAsync();
      await WatchStore.add(kDuneAtBroadway);
      await WatchStore.update(kDuneAtBroadway.copyWith(alertStyle: AlertStyle.notification));
      expect((await WatchStore.find(kDuneAtBroadway.id))!.alertStyle, AlertStyle.notification);

      await prefs.setStringList(WatchStore.seenKeyFor(kDuneAtBroadway.id), ['20261220']);
      await WatchStore.remove(kDuneAtBroadway.id);
      expect(await WatchStore.load(), isEmpty);
      expect(await prefs.getStringList(WatchStore.seenKeyFor(kDuneAtBroadway.id)), isNull);
    });
  });

  test('urlFor swaps the date and keeps the query', () {
    final w = WatchConfig.fromJson({
      ...kDuneAtBroadway.toJson(),
      'pageUrl': 'https://in.bookmyshow.com/movies/coimbatore/dune-part-three/buytickets/ET00526290/20261220?language=english',
    });
    expect(w.startDate, '20261220');
    expect(
      w.urlFor('20261221').toString(),
      'https://in.bookmyshow.com/movies/coimbatore/dune-part-three/buytickets/ET00526290/20261221?language=english',
    );
  });

  group('PageInfo', () {
    final url = Uri.parse('https://in.bookmyshow.com/movies/coimbatore/dune-part-three/buytickets/ET00526290/20261220');

    test('only buytickets pages for a date can be watched', () {
      expect(PageInfo.isWatchable(url), isTrue);
      expect(PageInfo.isWatchable(Uri.parse('https://in.bookmyshow.com/explore/home/coimbatore')), isFalse);
      expect(PageInfo.isWatchable(Uri.parse('https://example.com/buytickets/ET1/20261220')), isFalse);
    });

    test('reads title, format, city and theatres', () {
      final info = PageInfo.fromPage(
        url: url,
        title: 'Dune: Part Three Movie Showtimes in Coimbatore | BookMyShow',
        h1: '',
        lines: [
          'English • IMAX 2D',
          'Broadway Cinemas: Coimbatore',
          '10:30 AM',
          'Runtime: 2h 46m',
          'KG Cinemas: RS Puram',
        ],
      );
      expect(info.movieTitle, 'Dune: Part Three');
      expect(info.format, 'IMAX 2D');
      expect(info.city, 'Coimbatore');
      expect(info.theatres, ['Broadway Cinemas: Coimbatore', 'KG Cinemas: RS Puram']);
    });

    test('falls back to the URL when the page says little', () {
      final info = PageInfo.fromPage(url: url, title: '', h1: '', lines: const []);
      expect(info.movieTitle, 'Dune Part Three');
      expect(info.format, '');
      expect(info.theatres, isEmpty);
    });
  });
}
