import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_system/core/errors/app_failure.dart';
import 'package:stock_system/core/errors/result.dart';
import 'package:stock_system/data/bootstrap/app_seeder.dart';
import 'package:stock_system/data/db/app_database.dart';
import 'package:stock_system/data/repositories/location_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late LocationRepository repository;
  late SeedResult seeded;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repository = LocationRepository(db);
    seeded = await AppSeeder(db).ensureSeeded();
  });

  tearDown(() async {
    await db.close();
  });

  test('creates a location with a normalized code', () async {
    final result = await repository.createLocation(
      businessId: seeded.business.id,
      code: ' wh2 ',
      name: ' Warehouse 2 ',
      deviceId: seeded.deviceId,
      type: 'warehouse',
    );

    final location = (result as Success<Location>).value;
    expect(location.code, 'WH2');
    expect(location.name, 'Warehouse 2');
    expect(location.type, 'warehouse');

    final locations = await repository.watchLocations().first;
    expect(locations.map((location) => location.code), contains('WH2'));
  });

  test('rejects an empty code or name', () async {
    final emptyCode = await repository.createLocation(
      businessId: seeded.business.id,
      code: '  ',
      name: 'Warehouse',
      deviceId: seeded.deviceId,
    );
    expect(
      (emptyCode as Failure<Location>).failure,
      isA<ValidationFailure>(),
    );

    final emptyName = await repository.createLocation(
      businessId: seeded.business.id,
      code: 'WH3',
      name: '  ',
      deviceId: seeded.deviceId,
    );
    expect(
      (emptyName as Failure<Location>).failure,
      isA<ValidationFailure>(),
    );
  });

  test('rejects a duplicate location code', () async {
    final duplicate = await repository.createLocation(
      businessId: seeded.business.id,
      code: 'main',
      name: 'Another main',
      deviceId: seeded.deviceId,
    );

    expect(
      (duplicate as Failure<Location>).failure,
      isA<ValidationFailure>(),
    );
  });

  test('rejects a name longer than 200 characters', () async {
    final result = await repository.createLocation(
      businessId: seeded.business.id,
      code: 'WH4',
      name: 'a' * 201,
      deviceId: seeded.deviceId,
    );

    expect(
      (result as Failure<Location>).failure,
      isA<ValidationFailure>(),
    );
  });

  test('watchDefault selects active MAIN only', () async {
    final defaultLocation =
        await db.locationDao.watchDefault(seeded.business.id).first;
    expect(defaultLocation?.code, 'MAIN');

    // Bypass the DAO guard to simulate a row deactivated by sync or a direct
    // write, then confirm the default query ignores it.
    await (db.update(db.locations)
          ..where((location) => location.id.equals(seeded.defaultLocation.id)))
        .write(const LocationsCompanion(isActive: Value(false)));

    expect(
      await db.locationDao.watchDefault(seeded.business.id).first,
      isNull,
    );
  });

  test('DAO guard refuses to deactivate MAIN', () async {
    final changed =
        await db.locationDao.deactivateLocation(seeded.defaultLocation.id);

    expect(changed, 0);
    final location = await db.locationDao.getById(seeded.defaultLocation.id);
    expect(location?.isActive, isTrue);
  });

  test('seeder reactivates an inactive MAIN', () async {
    await (db.update(db.locations)
          ..where((location) => location.id.equals(seeded.defaultLocation.id)))
        .write(const LocationsCompanion(isActive: Value(false)));

    final reseeded = await AppSeeder(db).ensureSeeded();

    expect(reseeded.defaultLocation.isActive, isTrue);
  });

  test('protects the default location from deactivation', () async {
    final result = await repository.deactivateLocation(
      locationId: seeded.defaultLocation.id,
    );

    expect((result as Failure<void>).failure, isA<ValidationFailure>());
  });

  test('reports a soft-deleted location as not found', () async {
    final created = await repository.createLocation(
      businessId: seeded.business.id,
      code: 'WH2',
      name: 'Warehouse 2',
      deviceId: seeded.deviceId,
      type: 'warehouse',
    );
    final location = (created as Success<Location>).value;

    await (db.update(db.locations)..where((row) => row.id.equals(location.id)))
        .write(LocationsCompanion(deletedAt: Value(DateTime.now().toUtc())));

    final result = await repository.deactivateLocation(
      locationId: location.id,
    );

    expect(
      (result as Failure<void>).failure,
      isA<NotFoundFailure>(),
    );
  });

  test('deactivates a non-default location', () async {
    final created = await repository.createLocation(
      businessId: seeded.business.id,
      code: 'WH2',
      name: 'Warehouse 2',
      deviceId: seeded.deviceId,
      type: 'warehouse',
    );
    final location = (created as Success<Location>).value;

    final result = await repository.deactivateLocation(
      locationId: location.id,
    );

    expect(result, isA<Success<void>>());
    final updated = await db.locationDao.getById(location.id);
    expect(updated?.isActive, isFalse);
  });
}
