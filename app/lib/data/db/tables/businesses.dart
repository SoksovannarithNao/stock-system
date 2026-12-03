import 'package:drift/drift.dart';

import '../converters.dart';

@DataClassName('Business')
class Businesses extends Table {
  TextColumn get id => text()();

  TextColumn get name => text().withLength(min: 1, max: 200)();

  TextColumn get currencyCode =>
      text().named('currency_code').withLength(min: 3, max: 3)();

  TextColumn get timezone =>
      text().named('timezone').withDefault(const Constant('UTC'))();

  TextColumn get settingsJson =>
      text().named('settings_json').withDefault(const Constant('{}'))();

  IntColumn get version => integer().withDefault(const Constant(0))();

  TextColumn get createdAt =>
      text().named('created_at').map(const IsoDateTimeConverter())();

  TextColumn get updatedAt =>
      text().named('updated_at').map(const IsoDateTimeConverter())();

  TextColumn get updatedBy => text().named('updated_by').nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
