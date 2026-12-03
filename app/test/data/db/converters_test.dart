import 'package:flutter_test/flutter_test.dart';
import 'package:stock_system/data/db/converters.dart';

void main() {
  group('IsoDateTimeConverter', () {
    test('always writes exactly three fractional digits', () {
      const converter = IsoDateTimeConverter();

      final withMicros = converter.toSql(
        DateTime.utc(2026, 1, 1, 0, 0, 0, 123, 456),
      );
      expect(withMicros, '2026-01-01T00:00:00.123Z');

      final withoutMillis = converter.toSql(DateTime.utc(2026, 1, 1));
      expect(withoutMillis, '2026-01-01T00:00:00.000Z');
    });

    test('stored timestamps sort chronologically as text', () {
      const converter = IsoDateTimeConverter();
      final before = converter.toSql(DateTime.utc(2026, 1, 1));
      final after = converter.toSql(
        DateTime.utc(2026, 1, 1, 0, 0, 0, 1),
      );

      expect(before.compareTo(after), lessThan(0));
    });
  });
}
