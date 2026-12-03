import 'package:drift/drift.dart';

import '../converters.dart';
import 'locations.dart';
import 'products.dart';

/// Derived local cache: `SUM(stock_movements.quantity_delta)` per product and
/// location. Never pushed as an operation and never the source of truth.
@DataClassName('StockBalance')
class StockBalances extends Table {
  TextColumn get productId =>
      text().named('product_id').references(Products, #id)();

  TextColumn get locationId =>
      text().named('location_id').references(Locations, #id)();

  IntColumn get quantity => integer().withDefault(const Constant(0))();

  TextColumn get updatedAt =>
      text().named('updated_at').map(const IsoDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {productId, locationId};
}
