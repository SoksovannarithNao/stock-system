import 'package:drift/drift.dart';

import '../converters.dart';
import 'locations.dart';
import 'products.dart';

/// Append-only stock ledger. Rows are inserted, never updated or deleted;
/// corrections are new compensating movements. Server acknowledgment metadata
/// lives in `movement_sync_status`.
@TableIndex(
  name: 'movements_product_occurred',
  columns: {#productId, #occurredAt},
)
@TableIndex(
  name: 'movements_location_occurred',
  columns: {#locationId, #occurredAt},
)
@TableIndex(name: 'movements_transfer', columns: {#transferId})
@DataClassName('StockMovement')
class StockMovements extends Table {
  TextColumn get id => text()();

  TextColumn get productId =>
      text().named('product_id').references(Products, #id)();

  TextColumn get locationId =>
      text().named('location_id').references(Locations, #id)();

  TextColumn get type => text()();

  IntColumn get quantityDelta => integer().named('quantity_delta')();

  IntColumn get unitCostMinor =>
      integer().named('unit_cost_minor').nullable()();

  TextColumn get currencyCode =>
      text().named('currency_code').withLength(min: 3, max: 3)();

  TextColumn get referenceType => text().named('reference_type').nullable()();

  TextColumn get referenceId => text().named('reference_id').nullable()();

  TextColumn get transferId => text().named('transfer_id').nullable()();

  TextColumn get reasonCode => text().named('reason_code').nullable()();

  TextColumn get note => text().nullable()();

  TextColumn get occurredAt =>
      text().named('occurred_at').map(const IsoDateTimeConverter())();

  /// SHA-256 over the immutable domain fields only. Computed in Phase 2 when
  /// movement entry is implemented.
  TextColumn get contentHash => text().named('content_hash')();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
        "CHECK (type IN ('opening', 'receipt', 'issue', 'adjustment_in', "
            "'adjustment_out', 'sale', 'return_in', 'return_out', "
            "'transfer_out', 'transfer_in'))",
        'CHECK (quantity_delta <> 0)',
        'CHECK (unit_cost_minor IS NULL OR unit_cost_minor >= 0)',
        'CHECK (length(content_hash) > 0)',
      ];
}
