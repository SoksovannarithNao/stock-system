import 'package:drift/drift.dart';

import '../converters.dart';
import 'businesses.dart';
import 'categories.dart';

@TableIndex.sql(
  'CREATE UNIQUE INDEX products_business_sku_unique '
  'ON products (business_id, sku) WHERE deleted_at IS NULL',
)
@TableIndex.sql(
  'CREATE UNIQUE INDEX products_business_barcode_unique '
  'ON products (business_id, barcode) '
  'WHERE barcode IS NOT NULL AND deleted_at IS NULL',
)
@TableIndex(name: 'products_category', columns: {#categoryId})
@TableIndex(name: 'products_active', columns: {#businessId, #isActive})
@DataClassName('Product')
class Products extends Table {
  TextColumn get id => text()();

  TextColumn get businessId =>
      text().named('business_id').references(Businesses, #id)();

  TextColumn get sku => text().withLength(min: 1, max: 100)();

  TextColumn get requestedSku => text().named('requested_sku').nullable()();

  TextColumn get barcode => text().nullable()();

  TextColumn get requestedBarcode =>
      text().named('requested_barcode').nullable()();

  TextColumn get name => text().withLength(min: 1, max: 300)();

  TextColumn get description => text().nullable()();

  TextColumn get categoryId =>
      text().named('category_id').references(Categories, #id).nullable()();

  TextColumn get unit => text().withDefault(const Constant('pcs'))();

  IntColumn get costPriceMinor =>
      integer().named('cost_price_minor').withDefault(const Constant(0))();

  IntColumn get salePriceMinor =>
      integer().named('sale_price_minor').withDefault(const Constant(0))();

  IntColumn get reorderLevel =>
      integer().named('reorder_level').withDefault(const Constant(0))();

  BoolColumn get isActive =>
      boolean().named('is_active').withDefault(const Constant(true))();

  TextColumn get imagePath => text().named('image_path').nullable()();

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
        'CHECK (cost_price_minor >= 0)',
        'CHECK (sale_price_minor >= 0)',
        'CHECK (reorder_level >= 0)',
      ];
}
