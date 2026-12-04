import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'alert_notifier.dart';
import 'bms_page_reader.dart';
import 'watch_config.dart';
import 'watch_state.dart';
import 'watch_store.dart';

/// Checks one watch, and decides what to do about the result. Runs inside
/// the background service (one Watcher per watch); the service decides when
/// to call [runCheck].
class Watcher {
  Watcher({
    required this.config,
    required this.reader,
    required this.notifier,
    required this.onChanged,
  });

  /// Replaced by the service when the user edits the watch (e.g. alert style).
  WatchConfig config;
  final BmsPageReader reader;
  final AlertNotifier notifier;

  /// Called after every state change (to update the screen and the silent notification).
  final void Function(WatchState state) onChanged;

  late WatchState state;

  /// Dates already open when watching started, or already alerted. Saved on
  /// the phone, so restarting doesn't re-alert for them.
  Set<String> _seen = {};
  static SharedPreferencesAsync get _prefs => SharedPreferencesAsync();

  bool _checking = false;
  int _failuresInARow = 0;

  bool get isStopped => state.status == WatchStatus.stopped;

  Future<void> load() async {
    state = await WatchState.load(config.id);
    _seen = (await _prefs.getStringList(WatchStore.seenKeyFor(config.id)) ?? []).toSet();
  }

  /// A scheduled check is skipped while stopped; [manual] (the "Check now"
  /// button) runs anyway and resumes watching.
  ///
  /// [simulateOpen] is for testing: a real check, but the first closed date
  /// is treated as just opened, so the full alarm flow runs. Nothing is
  /// saved as seen, so the real opening still rings later.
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

    state.lastCheck = DateTime.now();
    if (!isStopped) state.status = WatchStatus.waiting;
    _checking = false;
    await _publish();
  }

  Future<void> setNextCheck(DateTime time) async {
    state.nextCheck = time;
    await _publish();
  }

  Future<void> _check({bool simulateOpen = false}) async {
    final page = await reader.load(config.urlFor(_pageDate()), theatreName: config.theatreName);
    if (page.blocked) return _stop('BookMyShow showed a block / "are you human" page.');

    if (page.dates.isEmpty) {
      throw PageLoadException('no dates found: the page may have changed layout');
    }
    state.dates = page.dates;

    final open = page.openDates.map((d) => d.dateKey).toSet();
    if (_seen.isEmpty) {
      await _saveSeen(open);
      _log('Started. Already open: ${_labels(page.openDates)}');
      if (!simulateOpen) return;
    }

    if (simulateOpen) return _simulateOpening(page);

    final newlyOpen = page.openDates.where((d) => !_seen.contains(d.dateKey)).toList();
    if (newlyOpen.isEmpty) {
      return _log('No change. Open: ${_labels(page.openDates)}');
    }

    for (final date in newlyOpen) {
      // The strip is for the whole city; confirm the theatre has shows that day.
      final datePage = await reader.load(config.urlFor(date.dateKey), theatreName: config.theatreName);
      if (datePage.blocked) return _stop('BookMyShow showed a block / "are you human" page.');

      final atTheatre = datePage.url.contains(date.dateKey) && datePage.theatreFound;
      if (atTheatre) {
        await _saveSeen({..._seen, date.dateKey});
        _log('🎉 ${date.shortLabel} opened at ${config.theatreName}!');
        await _ringAlarm(date);
      } else {
        // Leave it unseen so the next check looks again.
        _log('${date.shortLabel} opened in the city, but not at ${config.theatreName} yet.');
      }
    }
  }

  /// Test path: same steps as a real opening (including loading that date's
  /// page), but the theatre check is only logged and nothing is saved.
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
        '(ignored for the test). Ringing alarm.');
    await _ringAlarm(date, test: true);
  }

  /// Rings or notifies, depending on the watch's alert style.
  Future<void> _ringAlarm(DateCell date, {bool test = false}) => notifier.showBooking(
        BookingAlarm(
          id: BookingAlarm.idFor(config.id, date.dateKey),
          watchId: config.id,
          dateLabel: date.shortLabel,
          movie: config.label,
          theatre: config.theatreName,
          url: config.urlFor(date.dateKey).toString(),
          isTest: test,
        ),
        ring: config.alertStyle == AlertStyle.alarm,
      );

  /// Open the page on the earliest seen date that hasn't passed, so the
  /// URL stays valid as days go by.
  String _pageDate() {
    final now = DateTime.now();
    final today = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final upcoming = _seen.where((d) => d.compareTo(today) >= 0).toList()..sort();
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

  void _log(String message) {
    state.log.insert(0, LogEntry(message));
    if (state.log.length > 100) state.log.removeLast();
    debugPrint('[notifyme] $message');
  }

  Future<void> _publish() async {
    await state.save();
    onChanged(state);
  }
}
