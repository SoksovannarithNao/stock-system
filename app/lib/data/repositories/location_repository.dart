import 'package:drift/drift.dart';
import 'package:drift/remote.dart' show DriftRemoteException;
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../../core/constants/defaults.dart';
import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/ids.dart';
import '../db/app_database.dart';

class LocationRepository {
  LocationRepository(this._db);

  final AppDatabase _db;

  static const Set<String> _validTypes = {'store', 'warehouse', 'other'};

  static const int _sqliteConstraintUnique = 2067;

  static const int _maxNameLength = 200;

  Stream<List<Location>> watchLocations() => _db.locationDao.watchAll();

  Future<Result<Location>> createLocation({
    required String businessId,
    required String code,
    required String name,
    required String deviceId,
    String type = 'store',
  }) async {
    final normalizedCode = code.trim().toUpperCase();
    final normalizedName = name.trim();

    if (normalizedCode.isEmpty) {
      return const Failure(
        ValidationFailure('Location code is required.'),
      );
    }
    if (normalizedName.isEmpty) {
      return const Failure(
        ValidationFailure('Location name is required.'),
      );
    }
    if (normalizedName.length > _maxNameLength) {
      return const Failure(
        ValidationFailure(
          'Location name must be 200 characters or fewer.',
        ),
      );
    }
    if (!_validTypes.contains(type)) {
      return const Failure(
        ValidationFailure('Unknown location type.'),
      );
    }

    try {
      return await _db.transaction<Result<Location>>(() async {
        final now = DateTime.now().toUtc();
        final location = await _db.locationDao.insertLocation(
          LocationsCompanion.insert(
            id: newId(),
            businessId: businessId,
            code: normalizedCode,
            name: normalizedName,
            type: Value(type),
            originDeviceId: Value(deviceId),
            createdAt: now,
            updatedAt: now,
          ),
        );

        return Success(location);
      });
    } catch (error, stackTrace) {
      if (_isUniqueConstraint(error)) {
        return const Failure(
          ValidationFailure('That location code is already in use.'),
        );
      }
      return Failure(
        StorageFailure(
          'Could not save the location.',
          cause: error,
          stackTrace: stackTrace,
        ),
      );
    }
  }

  /// Deactivates a non-default location. The default location is protected so
  /// the dashboard always has a location to show.
  Future<Result<void>> deactivateLocation({required String locationId}) async {
    try {
      return await _db.transaction<Result<void>>(() async {
        final location = await _db.locationDao.getById(locationId);
        if (location == null) {
          return const Failure(NotFoundFailure('Location not found.'));
        }
        if (location.code == kDefaultLocationCode) {
          return const Failure(
            ValidationFailure('The default location cannot be deactivated.'),
          );
        }

        final changed = await _db.locationDao.deactivateLocation(locationId);
        if (changed == 0) {
          return const Failure(NotFoundFailure('Location not found.'));
        }
        return const Success<void>(null);
      });
    } catch (error, stackTrace) {
      return Failure(
        StorageFailure(
          'Could not deactivate the location.',
          cause: error,
          stackTrace: stackTrace,
        ),
      );
    }
  }

  /// Background isolates wrap SQLite errors in [DriftRemoteException], while
  /// in-memory databases surface [SqliteException] directly.
  static bool _isUniqueConstraint(Object error) {
    if (error is SqliteException) {
      return error.extendedResultCode == _sqliteConstraintUnique;
    }
    if (error is DriftRemoteException) {
      final cause = error.remoteCause;
      return cause is SqliteException &&
          cause.extendedResultCode == _sqliteConstraintUnique;
    }
    return false;
  }
}
