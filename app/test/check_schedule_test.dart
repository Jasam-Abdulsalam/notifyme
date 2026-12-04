import 'package:flutter_test/flutter_test.dart';
import 'package:notifyme/filters.dart';

void main() {
  final quiet = kQuietHours.copyWith(on: true); // 11 PM – 7 AM
  final busy = kBusyHours.copyWith(on: true); // 10 AM – 1 PM
  DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 10, h, m);
  DateTime next(DateTime now, {DailyHours? q, DailyHours? b}) =>
      CheckSchedule.nextAfter(now, quiet: q ?? kQuietHours, busyHours: b ?? kBusyHours);

  test('every 20 minutes when nothing is on', () {
    expect(next(at(15), q: quiet, b: busy), at(15, 20));
    expect(next(at(11)), at(11, 20)); // busy hours off
  });

  test('every 10 minutes in busy hours', () {
    expect(next(at(11), q: quiet, b: busy), at(11, 10));
  });

  test('checks right when busy hours start', () {
    expect(next(at(9, 50), b: busy), at(10));
    expect(next(at(9, 57), b: busy), at(10, 17)); // too close to be worth an extra check
  });

  test('hourly in quiet hours, and right as they end', () {
    expect(next(at(2), q: quiet), at(3));
    expect(next(at(6, 30), q: quiet), at(7));
  });

  test('quiet hours win over busy hours', () {
    final nightBusy = busy.copyWith(window: const TimeWindow(0, 4 * 60));
    expect(CheckSchedule.intervalAt(at(1), quiet: quiet, busyHours: nightBusy), CheckSchedule.night);
  });

  test('busy hours across midnight', () {
    final late = busy.copyWith(window: const TimeWindow(22 * 60, 2 * 60));
    expect(late.covers(at(23)), isTrue);
    expect(late.covers(at(1, 59)), isTrue);
    expect(late.covers(at(2)), isFalse);
  });
}
