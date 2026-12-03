import 'package:drift/drift.dart';

import '../../../core/constants/defaults.dart';
import '../app_database.dart';
import '../tables/locations.dart';

part 'location_dao.g.dart';

@DriftAccessor(tables: [Locations])
class LocationDao extends DatabaseAccessor<AppDatabase>
    with _$LocationDaoMixin {
  LocationDao(super.db);

  Stream<List<Location>> watchAll() {
    return (select(locations)
          ..where((location) => location.deletedAt.isNull())
          ..orderBy([(location) => OrderingTerm.asc(location.name)]))
        .watch();
  }

  Stream<Location?> watchDefault(String businessId) {
    // The default location is MAIN by code, and only while it is active.
    // Deactivating it is blocked in both the DAO and LocationRepository.
    return (select(locations)
          ..where(
            (location) =>
                location.businessId.equals(businessId) &
                location.code.equals(kDefaultLocationCode) &
                location.isActive.equals(true) &
                location.deletedAt.isNull(),
          )
          ..orderBy([(location) => OrderingTerm.asc(location.createdAt)])
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<Location?> getById(String id) {
    return (select(locations)
          ..where(
            (location) => location.id.equals(id) & location.deletedAt.isNull(),
          ))
        .getSingleOrNull();
  }

  Future<Location?> getByCode(String businessId, String code) {
    return (select(locations)
          ..where(
            (location) =>
                location.businessId.equals(businessId) &
                location.code.equals(code) &
                location.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  Future<Location> insertLocation(LocationsCompanion entry) {
    return into(locations).insertReturning(entry);
  }

  /// Deactivates a location unless it is the default `MAIN` location or has
  /// been soft-deleted. Returns the number of rows changed (0 when the guard
  /// blocks the update).
  Future<int> deactivateLocation(String id) {
    return (update(locations)
          ..where(
            (location) =>
                location.id.equals(id) &
                location.code.isNotValue(kDefaultLocationCode) &
                location.deletedAt.isNull(),
          ))
        .write(
      LocationsCompanion(
        isActive: const Value(false),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<int> reactivateLocation(String id) {
    return (update(locations)
          ..where(
            (location) => location.id.equals(id) & location.deletedAt.isNull(),
          ))
        .write(
      LocationsCompanion(
        isActive: const Value(true),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }
}
