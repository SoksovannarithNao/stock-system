import 'package:drift/drift.dart';

import 'connection.dart';
import 'converters.dart';
import 'daos/business_dao.dart';
import 'daos/location_dao.dart';
import 'daos/movement_dao.dart';
import 'daos/product_dao.dart';
import 'daos/sync_state_dao.dart';
import 'tables/businesses.dart';
import 'tables/categories.dart';
import 'tables/locations.dart';
import 'tables/movement_sync_status.dart';
import 'tables/products.dart';
import 'tables/stock_balances.dart';
import 'tables/stock_movements.dart';
import 'tables/sync_state.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Businesses,
    Locations,
    Categories,
    Products,
    StockMovements,
    MovementSyncStatus,
    StockBalances,
    SyncState,
  ],
  daos: [
    BusinessDao,
    LocationDao,
    ProductDao,
    MovementDao,
    SyncStateDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  AppDatabase.open() : super(openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (migrator) async {
        await migrator.createAll();
        await _createImmutabilityTriggers();
        await _createMovementValidationTriggers();
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
    );
  }

  Future<void> _createImmutabilityTriggers() async {
    await customStatement(
      'CREATE TRIGGER IF NOT EXISTS stock_movements_no_update '
      'BEFORE UPDATE ON stock_movements '
      "BEGIN SELECT RAISE(ABORT, 'stock_movements is append-only'); END",
    );
    await customStatement(
      'CREATE TRIGGER IF NOT EXISTS stock_movements_no_delete '
      'BEFORE DELETE ON stock_movements '
      "BEGIN SELECT RAISE(ABORT, 'stock_movements is append-only'); END",
    );
  }

  Future<void> _createMovementValidationTriggers() async {
    await customStatement(
      'CREATE TRIGGER IF NOT EXISTS stock_movements_reason_required '
      'BEFORE INSERT ON stock_movements '
      "WHEN NEW.type IN ('issue', 'adjustment_in', 'adjustment_out', "
      "'sale', 'return_out') "
      'AND (NEW.reason_code IS NULL OR TRIM(NEW.reason_code) = \'\') '
      "BEGIN SELECT RAISE(ABORT, 'reason_code required'); END",
    );
    await customStatement(
      'CREATE TRIGGER IF NOT EXISTS stock_movements_reason_code_valid '
      'BEFORE INSERT ON stock_movements '
      'WHEN NEW.reason_code IS NOT NULL '
      'AND NEW.reason_code NOT IN ('
      "'count_correction', 'damaged', 'expired', 'theft_loss', "
      "'data_entry_error', 'supplier_correction', 'other', 'sale', "
      "'internal_use', 'supplier_return') "
      "BEGIN SELECT RAISE(ABORT, 'invalid reason_code'); END",
    );
    await customStatement(
      'CREATE TRIGGER IF NOT EXISTS stock_movements_other_note_required '
      'BEFORE INSERT ON stock_movements '
      "WHEN NEW.reason_code = 'other' "
      "AND (NEW.note IS NULL OR TRIM(NEW.note) = '') "
      "BEGIN SELECT RAISE(ABORT, 'note required for reason other'); END",
    );
    await customStatement(
      'CREATE TRIGGER IF NOT EXISTS stock_movements_sign_check '
      'BEFORE INSERT ON stock_movements '
      'WHEN (NEW.type IN ('
      "'opening', 'receipt', 'return_in', 'transfer_in', 'adjustment_in') "
      'AND NEW.quantity_delta < 0) '
      'OR (NEW.type IN ('
      "'issue', 'sale', 'return_out', 'transfer_out', 'adjustment_out') "
      'AND NEW.quantity_delta > 0) '
      "BEGIN SELECT RAISE(ABORT, 'quantity sign does not match type'); END",
    );
    await customStatement(
      'CREATE TRIGGER IF NOT EXISTS stock_movements_transfer_required '
      'BEFORE INSERT ON stock_movements '
      "WHEN NEW.type IN ('transfer_in', 'transfer_out') "
      'AND (NEW.transfer_id IS NULL OR TRIM(NEW.transfer_id) = \'\') '
      "BEGIN SELECT RAISE(ABORT, 'transfer_id required'); END",
    );
  }
}
