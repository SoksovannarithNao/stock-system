import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:stock_system/core/ids/ids.dart';
import 'package:stock_system/data/bootstrap/app_seeder.dart';
import 'package:stock_system/data/db/app_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Future<SeedResult> seed() => AppSeeder(db).ensureSeeded();

  Future<Product> createProduct(SeedResult seedResult) {
    final now = DateTime.now().toUtc();
    return db.into(db.products).insertReturning(
          ProductsCompanion.insert(
            id: newId(),
            businessId: seedResult.business.id,
            sku: 'SKU-1',
            name: 'Widget',
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> insertMovement({
    required SeedResult seedResult,
    required Product product,
    required String type,
    required int delta,
    String? reasonCode,
    String? note,
    String? transferId,
  }) {
    return db.into(db.stockMovements).insert(
          StockMovementsCompanion.insert(
            id: newId(),
            productId: product.id,
            locationId: seedResult.defaultLocation.id,
            type: type,
            quantityDelta: delta,
            currencyCode: 'USD',
            occurredAt: DateTime.now().toUtc(),
            contentHash: 'test-hash',
            reasonCode: Value(reasonCode),
            note: Value(note),
            transferId: Value(transferId),
          ),
        );
  }

  test('schema seeds one business, one device, and one default location',
      () async {
    final first = await seed();

    expect(first.createdBusiness, isTrue);
    expect(first.createdLocation, isTrue);
    expect(first.business.name, 'My Business');
    expect(first.business.currencyCode, 'USD');
    expect(first.defaultLocation.code, 'MAIN');
    expect(first.defaultLocation.name, 'Main');
    expect(first.deviceId, isNotEmpty);

    final second = await seed();

    expect(second.createdBusiness, isFalse);
    expect(second.createdLocation, isFalse);
    expect(second.business.id, first.business.id);
    expect(second.defaultLocation.id, first.defaultLocation.id);
    expect(second.deviceId, first.deviceId);

    final locations = await db.locationDao.watchAll().first;
    expect(locations, hasLength(1));
  });

  test('database survives close and reopen without data loss', () async {
    final directory = await Directory.systemTemp.createTemp('stock_system_');
    addTearDown(() => directory.delete(recursive: true));

    final file = File(p.join(directory.path, 'test.sqlite'));

    final firstDb = AppDatabase(NativeDatabase(file));
    final firstSeed = await AppSeeder(firstDb).ensureSeeded();
    await firstDb.close();

    final secondDb = AppDatabase(NativeDatabase(file));
    final secondSeed = await AppSeeder(secondDb).ensureSeeded();

    expect(secondSeed.createdBusiness, isFalse);
    expect(secondSeed.createdLocation, isFalse);
    expect(secondSeed.business.id, firstSeed.business.id);
    expect(secondSeed.defaultLocation.id, firstSeed.defaultLocation.id);
    expect(secondSeed.deviceId, firstSeed.deviceId);

    await secondDb.close();
  });

  test('movements are append-only', () async {
    final seeded = await seed();
    final product = await createProduct(seeded);

    final movementId = newId();
    await db.into(db.stockMovements).insert(
          StockMovementsCompanion.insert(
            id: movementId,
            productId: product.id,
            locationId: seeded.defaultLocation.id,
            type: 'opening',
            quantityDelta: 10000,
            currencyCode: 'USD',
            occurredAt: DateTime.now().toUtc(),
            contentHash: 'hash-1',
          ),
        );

    final update = (db.update(db.stockMovements)
          ..where((movement) => movement.id.equals(movementId)))
        .write(const StockMovementsCompanion(note: Value('tampered')));

    await expectLater(update, throwsA(isA<Exception>()));

    final delete = (db.delete(db.stockMovements)
          ..where((movement) => movement.id.equals(movementId)))
        .go();

    await expectLater(delete, throwsA(isA<Exception>()));
  });

  test('movement validation rejects invalid ledger rows', () async {
    final seeded = await seed();
    final product = await createProduct(seeded);

    await expectLater(
      insertMovement(
        seedResult: seeded,
        product: product,
        type: 'issue',
        delta: -1000,
      ),
      throwsA(isA<Exception>()),
      reason: 'issue requires a reason code',
    );

    await expectLater(
      insertMovement(
        seedResult: seeded,
        product: product,
        type: 'receipt',
        delta: -1000,
      ),
      throwsA(isA<Exception>()),
      reason: 'receipt must increase stock',
    );

    await expectLater(
      insertMovement(
        seedResult: seeded,
        product: product,
        type: 'adjustment_out',
        delta: -1000,
        reasonCode: 'other',
      ),
      throwsA(isA<Exception>()),
      reason: 'reason other requires a note',
    );

    await expectLater(
      insertMovement(
        seedResult: seeded,
        product: product,
        type: 'adjustment_out',
        delta: -1000,
        reasonCode: 'not_a_reason',
      ),
      throwsA(isA<Exception>()),
      reason: 'reason codes must come from the documented list',
    );

    await expectLater(
      insertMovement(
        seedResult: seeded,
        product: product,
        type: 'opening',
        delta: 0,
      ),
      throwsA(isA<Exception>()),
      reason: 'quantity delta must not be zero',
    );

    await expectLater(
      insertMovement(
        seedResult: seeded,
        product: product,
        type: 'transfer_out',
        delta: -1000,
      ),
      throwsA(isA<Exception>()),
      reason: 'transfers require a transfer id',
    );
  });

  test('reasoned movements and valid operating rows are accepted', () async {
    final seeded = await seed();
    final product = await createProduct(seeded);

    await insertMovement(
      seedResult: seeded,
      product: product,
      type: 'adjustment_out',
      delta: -1000,
      reasonCode: 'damaged',
    );

    await insertMovement(
      seedResult: seeded,
      product: product,
      type: 'issue',
      delta: -500,
      reasonCode: 'other',
      note: 'Given to the technician for repair',
    );

    final balance = await db.movementDao
        .watchBalance(
          productId: product.id,
          locationId: seeded.defaultLocation.id,
        )
        .first;

    expect(balance, -1500);
  });

  test('active SKU is unique and can be reused after a soft delete', () async {
    final seeded = await seed();
    final first = await createProduct(seeded);
    final now = DateTime.now().toUtc();

    await expectLater(
      db.into(db.products).insert(
            ProductsCompanion.insert(
              id: newId(),
              businessId: seeded.business.id,
              sku: 'SKU-1',
              name: 'Duplicate',
              createdAt: now,
              updatedAt: now,
            ),
          ),
      throwsA(isA<Exception>()),
    );

    await (db.update(db.products)
          ..where((product) => product.id.equals(first.id)))
        .write(ProductsCompanion(deletedAt: Value(now)));

    await db.into(db.products).insert(
          ProductsCompanion.insert(
            id: newId(),
            businessId: seeded.business.id,
            sku: 'SKU-1',
            name: 'Replacement',
            createdAt: now,
            updatedAt: now,
          ),
        );
  });
}
