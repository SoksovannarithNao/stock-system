import 'package:drift/drift.dart';

import '../converters.dart';
import 'stock_movements.dart';

/// Local, mutable acknowledgment metadata for an immutable movement.
@TableIndex(name: 'movement_sync_state', columns: {#state})
@TableIndex(name: 'movement_sync_recorded_at', columns: {#recordedAt})
@DataClassName('MovementSyncStatusRow')
class MovementSyncStatus extends Table {
  TextColumn get movementId =>
      text().named('movement_id').references(StockMovements, #id)();

  TextColumn get state => text().withDefault(const Constant('pending'))();

  TextColumn get recordedBy => text().named('recorded_by').nullable()();

  TextColumn get deviceId => text().named('device_id').nullable()();

  TextColumn get recordedAt => text()
      .named('recorded_at')
      .map(const IsoDateTimeConverter())
      .nullable()();

  IntColumn get serverSeq => integer().named('server_seq').nullable()();

  TextColumn get rejectCode => text().named('reject_code').nullable()();

  TextColumn get rejectMessage => text().named('reject_message').nullable()();

  TextColumn get updatedAt =>
      text().named('updated_at').map(const IsoDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {movementId};

  @override
  List<String> get customConstraints => [
        "CHECK (state IN ('pending', 'accepted', 'flagged', 'rejected', "
            "'integrity_error'))",
      ];
}
