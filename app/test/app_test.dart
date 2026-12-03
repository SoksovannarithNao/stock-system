import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_system/app/app.dart';
import 'package:stock_system/app/providers.dart';
import 'package:stock_system/core/config/app_config.dart';
import 'package:stock_system/data/bootstrap/app_seeder.dart';
import 'package:stock_system/data/db/app_database.dart';
import 'package:stock_system/features/auth/application/session_controller.dart';
import 'package:stock_system/features/auth/data/secure_store.dart';
import 'package:stock_system/features/dashboard/application/foundation_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('foundation home shows seeded local data', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    // Database work runs in the real async zone; widget frames stay in the
    // test's fake async zone. The dashboard providers are then fed the seeded
    // rows so the test stays focused on rendering.
    final seeded = await _seed(tester, db);
    final container = _container(
      db: db,
      seeded: seeded,
      location: Stream.value(seeded.defaultLocation),
      productCount: Stream.value(0),
    );
    addTearDown(container.dispose);

    await _pumpApp(tester, container);

    expect(find.text('My Business'), findsOneWidget);
    expect(find.text('Main'), findsOneWidget);
    expect(find.text('Local database ready'), findsOneWidget);
    expect(find.text('PHASE 1'), findsOneWidget);
  });

  testWidgets('waits for every dashboard provider before showing readiness',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final seeded = await _seed(tester, db);
    final container = _container(
      db: db,
      seeded: seeded,
      location: const Stream.empty(),
      productCount: Stream.value(0),
    );
    addTearDown(container.dispose);

    await _pumpApp(tester, container, settle: false);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Local database ready'), findsNothing);
  });

  testWidgets('shows an error state instead of a dash', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final seeded = await _seed(tester, db);
    final container = _container(
      db: db,
      seeded: seeded,
      location: Stream.error(StateError('location unavailable')),
      productCount: Stream.value(0),
    );
    addTearDown(container.dispose);

    await _pumpApp(tester, container);

    expect(find.text('Could not load local data.'), findsOneWidget);
    expect(find.text('Local database ready'), findsNothing);
    expect(find.text('—'), findsNothing);
  });
}

Future<SeedResult> _seed(WidgetTester tester, AppDatabase db) async {
  late SeedResult seeded;
  await tester.runAsync(() async {
    seeded = await AppSeeder(db).ensureSeeded();
  });
  return seeded;
}

ProviderContainer _container({
  required AppDatabase db,
  required SeedResult seeded,
  required Stream<Location?> location,
  required Stream<int> productCount,
}) {
  return ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(
        AppConfig.fromValues(
          environmentName: 'dev',
          apiBaseUrl: 'http://localhost:8080',
        ),
      ),
      databaseProvider.overrideWithValue(db),
      secureStoreProvider.overrideWithValue(InMemorySecureStore()),
      businessProvider.overrideWith((ref) => Stream.value(seeded.business)),
      defaultLocationProvider.overrideWith((ref) => location),
      productCountProvider.overrideWith((ref) => productCount),
    ],
  );
}

Future<void> _pumpApp(
  WidgetTester tester,
  ProviderContainer container, {
  bool settle = true,
}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const StockSystemApp(),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}
