import 'package:drift/drift.dart';

import '../converters.dart';

/// Local-only key/value state (device id, sync cursors, lease checkpoints).
@DataClassName('SyncStateEntry')
class SyncState extends Table {
  TextColumn get stateKey => text().named('key')();

  TextColumn get value => text()();

  TextColumn get updatedAt =>
      text().named('updated_at').map(const IsoDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {stateKey};
}
