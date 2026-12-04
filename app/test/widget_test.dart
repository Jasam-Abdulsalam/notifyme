import 'package:flutter_test/flutter_test.dart';
import 'package:notifyme/bms_page_reader.dart';

void main() {
  group('BmsPageReader.toDateKey', () {
    test('reads a date cell label', () {
      expect(BmsPageReader.toDateKey('MON 21 DEC', 2026, 12), '20261221');
      expect(BmsPageReader.toDateKey('WED 16 DEC', 2026, 12), '20261216');
    });

    test('rolls into next year when the strip crosses January', () {
      expect(BmsPageReader.toDateKey('FRI 1 JAN', 2026, 12), '20270101');
    });

    test('ignores labels it does not understand', () {
      expect(BmsPageReader.toDateKey('TODAY', 2026, 12), isNull);
      expect(BmsPageReader.toDateKey('MON XX DEC', 2026, 12), isNull);
    });
  });
}
