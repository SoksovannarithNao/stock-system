import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/movement_sync_status.dart';
import '../tables/stock_movements.dart';

part 'movement_dao.g.dart';

@DriftAccessor(tables: [StockMovements, MovementSyncStatus])
class MovementDao extends DatabaseAccessor<AppDatabase>
    with _$MovementDaoMixin {
  MovementDao(super.db);

  Future<void> insertMovement(StockMovementsCompanion entry) async {
    await into(stockMovements).insert(entry);
  }

  Future<void> insertSyncStatus(MovementSyncStatusCompanion entry) async {
    await into(movementSyncStatus).insert(entry);
  }

  Stream<int> watchBalance({
    required String productId,
    required String locationId,
  }) {
    final total = stockMovements.quantityDelta.sum();
    final query = selectOnly(stockMovements)
      ..addColumns([total])
      ..where(
        stockMovements.productId.equals(productId) &
            stockMovements.locationId.equals(locationId),
      );

    return query.map((row) => row.read(total) ?? 0).watchSingle();
  }
}
