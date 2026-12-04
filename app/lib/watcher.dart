import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'alert_notifier.dart';
import 'bms_page_reader.dart';
import 'filters.dart';
import 'watch_config.dart';
import 'watch_state.dart';
import 'watch_store.dart';

/// Checks one watch, and decides what to do about the result. Runs inside
/// the background service (one Watcher per watch); the service decides when
/// to call [runCheck].
class Watcher {
  Watcher({
    required WatchConfig config,
    required this.reader,
    required this.notifier,
    required this.onChanged,
    DateTime Function()? clock,
  })  : _config = config,
        _clock = clock ?? DateTime.now;

  final BmsPageReader reader;
  final AlertNotifier notifier;

  /// Called after every state change (to update the screen and the silent notification).
  final void Function(WatchState state) onChanged;

  final DateTime Function() _clock;

  late WatchState state;

  /// Dates that need no more looking at: already open when watching started
  /// (unless they're one of the watch's chosen dates), skipped by the date
  /// filter, or already alerted. Saved, so restarting doesn't re-alert.
  Set<String> _seen = {};
  static SharedPreferencesAsync get _prefs => SharedPreferencesAsync();

  bool _checking = false;
  int _failuresInARow = 0;

  WatchConfig _config;
  WatchConfig get config => _config;

  /// Set by the service when the user edits the watch. If the chosen dates
  /// or the time window changed, the chosen dates are looked at again, so a
  /// date that's already open (with a show in the window) still alerts.
  set config(WatchConfig updated) {
    final old = _config;
    _config = updated;
    final filtersChanged =
        !listEquals(old.onlyDates, updated.onlyDates) || old.showsBetween != updated.showsBetween;
    if (filtersChanged && _seen.isNotEmpty && updated.onlyDates.isNotEmpty) {
      _saveSeen(_seen.difference(updated.onlyDates.toSet()));
    }
  }

  bool get isStopped => state.status == WatchStatus.stopped;

  String get _pendingKey => WatchStore.pendingKeyFor(config.id);

  Future<void> load() async {
    state = await WatchState.load(config.id);
    _seen = (await _prefs.getStringList(WatchStore.seenKeyFor(config.id)) ?? []).toSet();
  }

  /// A scheduled check is skipped while stopped; [manual] (the "Check now"
  /// button) runs anyway and resumes watching.
  ///
  /// [simulateOpen] is for testing: a real check, but the first closed date
  /// is treated as just opened, so the full alert flow runs. Nothing is
  /// saved as seen, so the real opening still alerts later.
  Future<void> runCheck({bool manual = false, bool simulateOpen = false}) async {
    if (_checking || (isStopped && !manual)) return;
    _checking = true;
    state
      ..status = WatchStatus.checking
      ..stopReason = null;
    await _publish();

    try {
      await _check(simulateOpen: simulateOpen);
      _failuresInARow = 0;
    } catch (e) {
      _failuresInARow++;
      _log('Check failed: $e');
      if (_failuresInARow == 3) {
        await notifier.show('notifyme: checks failing', '${config.label}: 3 checks in a row failed. Last error: $e');
      }
    }

    state.lastCheck = _clock();
    if (!isStopped) state.status = WatchStatus.waiting;
    _checking = false;
    await _publish();
  }

  Future<void> setNextCheck(DateTime time) async {
    state.nextCheck = time;
    await _publish();
  }

  /// Rings the alarms held back during quiet hours, once they're over.
  Future<void> ringHeldAlarms() async {
    final held = await _prefs.getStringList(_pendingKey) ?? const [];
    if (held.isEmpty || (await DailyHours.load(kQuietHours)).covers(_clock())) return;
    await _prefs.remove(_pendingKey);
    for (final payload in held) {
      final alarm = BookingAlarm.fromPayload(payload);
      if (alarm == null) continue;
      _log('⏰ Quiet hours over: ringing for ${alarm.dateLabel}.');
      await notifier.showBooking(alarm);
    }
    await _publish();
  }

  Future<void> _check({bool simulateOpen = false}) async {
    final page = await reader.load(config.urlFor(_pageDate()), theatreName: config.theatreName);
    if (page.blocked) return _stop('BookMyShow showed a block / "are you human" page.');

    if (page.dates.isEmpty) {
      throw PageLoadException('no dates found: the page may have changed layout');
    }
    state.dates = page.dates;

    if (_seen.isEmpty) {
      // Baseline: what's open now isn't news. Chosen dates are the exception:
      // they're looked at below, so one that's already bookable still alerts.
      final baseline = page.openDates.map((d) => d.dateKey).where((d) => !config.onlyDates.contains(d)).toSet();
      await _saveSeen({...baseline, _baselineMarker});
      _log('Started. Already open: ${_labels(page.openDates)}');
    }

    if (simulateOpen) return _simulateOpening(page);

    final newlyOpen = page.openDates.where((d) => !_seen.contains(d.dateKey)).toList();
    if (newlyOpen.isEmpty) {
      return _log('No change. Open: ${_labels(page.openDates)}');
    }

    for (final date in newlyOpen) {
      if (!config.wantsDate(date.dateKey)) {
        await _saveSeen({..._seen, date.dateKey});
        _log('${date.shortLabel} opened (not one of your dates).');
        continue;
      }

      // The strip is for the whole city; confirm the theatre has shows that day.
      final datePage = await reader.load(config.urlFor(date.dateKey), theatreName: config.theatreName);
      if (datePage.blocked) return _stop('BookMyShow showed a block / "are you human" page.');

      final atTheatre = datePage.url.contains(date.dateKey) && datePage.theatreFound;
      if (!atTheatre) {
        // Leave it unseen so the next check looks again.
        _log('${date.shortLabel} is open in the city, but not at ${config.theatreName} yet.');
        continue;
      }

      final (fits, times) = _fitsTimeWindow(datePage.showtimes);
      if (!fits) {
        // Shows may still be added later in the day's window: look again next time.
        _log('${date.shortLabel} is open at ${config.theatreName}, but no show '
            '${config.showsBetween!.label} yet (${_timeLabels(datePage.showtimes)}).');
        continue;
      }

      await _saveSeen({..._seen, date.dateKey});
      _log('🎉 ${date.shortLabel} opened at ${config.theatreName}${times.isEmpty ? '' : ': ${times.join(', ')}'}!');
      await _alert(date, times);
    }
  }

  /// Whether the shows fit the watch's time window, and the times to show
  /// in the alert. If the times couldn't be read at all, it alerts anyway
  /// (better a false alarm than a missed opening).
  (bool, List<String>) _fitsTimeWindow(List<DayMinutes> showtimes) {
    final window = config.showsBetween;
    if (window == null || showtimes.isEmpty) return (true, showtimes.map(formatMinutes).toList());
    final inWindow = showtimes.where(window.contains).toList();
    return (inWindow.isNotEmpty, inWindow.map(formatMinutes).toList());
  }

  /// Test path: same steps as a real opening (including loading that date's
  /// page), but the theatre and time checks are only logged, nothing is
  /// saved, and quiet hours are ignored so the test can be heard.
  Future<void> _simulateOpening(PageSnapshot page) async {
    final closed = page.dates.where((d) => !d.open).toList();
    if (closed.isEmpty) {
      return _log('🧪 Simulation: no closed date on the page to pretend with.');
    }
    final date = closed.first;
    _log('🧪 Simulation: pretending ${date.shortLabel} just opened.');

    final datePage = await reader.load(config.urlFor(date.dateKey), theatreName: config.theatreName);
    if (datePage.blocked) return _stop('BookMyShow showed a block / "are you human" page.');
    final atTheatre = datePage.url.contains(date.dateKey) && datePage.theatreFound;
    _log('🧪 Real ${date.shortLabel} page: ${atTheatre ? 'has' : 'no'} ${config.theatreName} shows '
        '(ignored for the test). Alerting.');
    await _alert(date, datePage.showtimes.map(formatMinutes).toList(), test: true);
  }

  /// Alerts in the watch's style. During quiet hours: a silent notification
  /// now, and an alarm-style watch rings when quiet hours end.
  Future<void> _alert(DateCell date, List<String> times, {bool test = false}) async {
    final alarm = BookingAlarm(
      id: BookingAlarm.idFor(config.id, date.dateKey),
      watchId: config.id,
      dateLabel: date.shortLabel,
      movie: config.label,
      theatre: config.theatreName,
      url: config.urlFor(date.dateKey).toString(),
      times: times,
      rings: config.alertStyle == AlertStyle.alarm,
      isTest: test,
    );
    final quiet = !test && (await DailyHours.load(kQuietHours)).covers(_clock());
    await notifier.showBooking(alarm, quiet: quiet);
    if (quiet && alarm.rings) {
      final held = await _prefs.getStringList(_pendingKey) ?? const [];
      await _prefs.setStringList(_pendingKey, [...held, alarm.toPayload()]);
      _log('🌙 Quiet hours: silent notification now, alarm when they end.');
    }
  }

  /// Marks that the first check happened, so a watch whose only open dates
  /// are its chosen dates doesn't redo the baseline every time.
  static const _baselineMarker = 'baseline';

  /// Open the page on the earliest seen date that hasn't passed, so the
  /// URL stays valid as days go by.
  String _pageDate() {
    final now = _clock();
    final today = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final upcoming = _seen.where((d) => d != _baselineMarker && d.compareTo(today) >= 0).toList()..sort();
    return upcoming.isNotEmpty ? upcoming.first : config.startDate;
  }

  Future<void> _stop(String reason) async {
    state
      ..status = WatchStatus.stopped
      ..stopReason = reason;
    _log('Stopped: $reason');
    await notifier.show(
      'notifyme paused ${config.movieTitle}',
      '$reason Please check BookMyShow yourself, then tap "Check now" in the app.',
    );
  }

  Future<void> _saveSeen(Set<String> dates) async {
    _seen = dates;
    await _prefs.setStringList(WatchStore.seenKeyFor(config.id), dates.toList()..sort());
  }

  String _labels(List<DateCell> dates) =>
      dates.isEmpty ? 'none' : dates.map((d) => d.shortLabel).join(', ');

  String _timeLabels(List<DayMinutes> times) => times.isEmpty ? 'no shows' : times.map(formatMinutes).join(', ');

  void _log(String message) {
    state.log.insert(0, LogEntry(message, _clock()));
    if (state.log.length > 100) state.log.removeLast();
    debugPrint('[notifyme] $message');
  }

  Future<void> _publish() async {
    await state.save();
    onChanged(state);
  }
}
