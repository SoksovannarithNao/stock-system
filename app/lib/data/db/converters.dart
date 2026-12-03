import 'package:drift/drift.dart';

/// Stores timestamps as ISO-8601 UTC text at millisecond precision, matching
/// the documented wire format (`2026-12-02T10:15:00.000Z`). The fixed three
/// fractional digits keep lexical ordering identical to chronological ordering.
class IsoDateTimeConverter extends TypeConverter<DateTime, String> {
  const IsoDateTimeConverter();

  @override
  DateTime fromSql(String fromDb) => DateTime.parse(fromDb).toUtc();

  @override
  String toSql(DateTime value) {
    // `toIso8601String()` writes three fractional digits for millisecond-only
    // values but six when microseconds are present. The six-digit form sorts
    // before the three-digit form at the same millisecond
    // (`...123456Z` < `...123Z`), so truncate to milliseconds to keep lexical
    // order chronological.
    final utc = value.toUtc();
    final millisecondPrecision = DateTime.fromMillisecondsSinceEpoch(
      utc.millisecondsSinceEpoch,
      isUtc: true,
    );
    return millisecondPrecision.toIso8601String();
  }
}
