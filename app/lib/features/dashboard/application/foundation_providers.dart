import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/db/app_database.dart';

final businessProvider = StreamProvider<Business?>(
  (ref) => ref.watch(databaseProvider).businessDao.watchFirst(),
);

final defaultLocationProvider = StreamProvider<Location?>((ref) {
  final business = ref.watch(businessProvider);
  return business.when(
    data: (value) => value == null
        ? Stream.value(null)
        : ref.watch(databaseProvider).locationDao.watchDefault(value.id),
    loading: () => const Stream.empty(),
    error: (error, stackTrace) => Stream.error(error, stackTrace),
  );
});

final productCountProvider = StreamProvider<int>(
  (ref) => ref.watch(databaseProvider).productDao.watchActiveCount(),
);
