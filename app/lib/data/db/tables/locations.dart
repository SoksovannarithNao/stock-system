import 'package:drift/drift.dart';

import '../converters.dart';
import 'businesses.dart';

@TableIndex.sql(
  'CREATE UNIQUE INDEX locations_business_code_unique '
  'ON locations (business_id, code) WHERE deleted_at IS NULL',
)
@TableIndex(name: 'locations_active', columns: {#businessId, #isActive})
@DataClassName('Location')
class Locations extends Table {
  TextColumn get id => text()();

  TextColumn get businessId =>
      text().named('business_id').references(Businesses, #id)();

  TextColumn get code => text()();

  TextColumn get name => text().withLength(min: 1, max: 200)();

  TextColumn get type => text().withDefault(const Constant('store'))();

  TextColumn get address => text().nullable()();

  BoolColumn get isActive =>
      boolean().named('is_active').withDefault(const Constant(true))();

  TextColumn get deletedAt =>
      text().named('deleted_at').map(const IsoDateTimeConverter()).nullable()();

  IntColumn get version => integer().withDefault(const Constant(0))();

  TextColumn get originDeviceId =>
      text().named('origin_device_id').nullable()();

  TextColumn get createdAt =>
      text().named('created_at').map(const IsoDateTimeConverter())();

  TextColumn get updatedAt =>
      text().named('updated_at').map(const IsoDateTimeConverter())();

  TextColumn get createdBy => text().named('created_by').nullable()();

  TextColumn get updatedBy => text().named('updated_by').nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
        "CHECK (type IN ('store', 'warehouse', 'other'))",
      ];
}
