import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:stock_system/core/errors/app_failure.dart';
import 'package:stock_system/core/errors/result.dart';
import 'package:stock_system/data/bootstrap/app_seeder.dart';
import 'package:stock_system/data/db/app_database.dart';
import 'package:stock_system/data/repositories/location_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The app opens the database with NativeDatabase.createInBackground, so
  // SQLite errors arrive wrapped in DriftRemoteException. Keep this test on
  // the same path; the in-memory tests alone cannot catch that difference.
  test('maps a background unique-constraint error to a validation failure',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('stock_system_bg_repo');
    final databaseFile = File(p.join(directory.path, 'stock_system.sqlite'));
    final db = AppDatabase(NativeDatabase.createInBackground(databaseFile));
    addTearDown(() async {
      await db.close();
      await directory.delete(recursive: true);
    });

    final seeded = await AppSeeder(db).ensureSeeded();
    final repository = LocationRepository(db);

    final first = await repository.createLocation(
      businessId: seeded.business.id,
      code: 'WH2',
      name: 'Warehouse 2',
      deviceId: seeded.deviceId,
      type: 'warehouse',
    );
    expect(first, isA<Success<Location>>());

    final duplicate = await repository.createLocation(
      businessId: seeded.business.id,
      code: 'wh2',
      name: 'Warehouse 2 again',
      deviceId: seeded.deviceId,
      type: 'warehouse',
    );

    final failure = (duplicate as Failure<Location>).failure;
    expect(failure, isA<ValidationFailure>());
    expect(failure.message, 'That location code is already in use.');
  });
}
