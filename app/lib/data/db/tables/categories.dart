import 'package:drift/drift.dart';

import '../converters.dart';
import 'businesses.dart';

@DataClassName('Category')
class Categories extends Table {
  TextColumn get id => text()();

  TextColumn get businessId =>
      text().named('business_id').references(Businesses, #id)();

  TextColumn get name => text().withLength(min: 1, max: 200)();

  TextColumn get parentId =>
      text().named('parent_id').references(Categories, #id).nullable()();

  IntColumn get sortOrder =>
      integer().named('sort_order').withDefault(const Constant(0))();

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
}
