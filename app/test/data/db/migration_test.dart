import 'package:drift_dev/api/migrations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_system/data/db/app_database.dart';

import '../../generated_migrations/schema.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('schema v1 matches the committed snapshot', () async {
    final verifier = SchemaVerifier(GeneratedHelper());
    final connection = await verifier.startAt(1);
    final db = AppDatabase(connection);
    addTearDown(db.close);

    await verifier.migrateAndValidate(db, 1);
  });
}
