import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/sync_state.dart';

part 'sync_state_dao.g.dart';

@DriftAccessor(tables: [SyncState])
class SyncStateDao extends DatabaseAccessor<AppDatabase>
    with _$SyncStateDaoMixin {
  SyncStateDao(super.db);

  Future<String?> getValue(String key) async {
    final query = select(syncState)
      ..where((entry) => entry.stateKey.equals(key))
      ..limit(1);
    final row = await query.getSingleOrNull();
    return row?.value;
  }

  Future<void> setValue(String key, String value) async {
    await into(syncState).insertOnConflictUpdate(
      SyncStateCompanion.insert(
        stateKey: key,
        value: value,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }
}
