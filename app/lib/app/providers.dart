import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../data/db/app_database.dart';
import '../data/repositories/location_repository.dart';

/// Overridden in `bootstrap()` before the app is rendered.
final appConfigProvider = Provider<AppConfig>(
  (ref) => throw StateError('appConfigProvider must be overridden.'),
);

/// Overridden in `bootstrap()` with the opened database.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw StateError('databaseProvider must be overridden.'),
);

final locationRepositoryProvider = Provider<LocationRepository>(
  (ref) => LocationRepository(ref.watch(databaseProvider)),
);
