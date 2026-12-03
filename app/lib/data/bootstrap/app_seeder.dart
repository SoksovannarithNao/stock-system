import 'package:drift/drift.dart';

import '../../core/constants/defaults.dart';
import '../../core/ids/ids.dart';
import '../db/app_database.dart';

/// Result of the first-run bootstrap. All values are stable across restarts.
class SeedResult {
  const SeedResult({
    required this.business,
    required this.defaultLocation,
    required this.deviceId,
    required this.createdBusiness,
    required this.createdLocation,
  });

  final Business business;
  final Location defaultLocation;
  final String deviceId;
  final bool createdBusiness;
  final bool createdLocation;
}

/// Idempotently creates the local business, device identity, and default
/// location. Phase 2 onboarding edits the provisional business defaults.
class AppSeeder {
  AppSeeder(this._db);

  final AppDatabase _db;

  static const String _deviceIdKey = 'device_id';

  Future<SeedResult> ensureSeeded() {
    return _db.transaction(() async {
      final deviceId = await _ensureDeviceId();
      final now = DateTime.now().toUtc();

      var business = await _db.businessDao.getFirst();
      var createdBusiness = false;
      if (business == null) {
        business = await _db.businessDao.insertBusiness(
          BusinessesCompanion.insert(
            id: newId(),
            name: 'My Business',
            currencyCode: 'USD',
            createdAt: now,
            updatedAt: now,
          ),
        );
        createdBusiness = true;
      }

      var location = await _db.locationDao.getByCode(
        business.id,
        kDefaultLocationCode,
      );
      var createdLocation = false;
      if (location == null) {
        location = await _db.locationDao.insertLocation(
          LocationsCompanion.insert(
            id: newId(),
            businessId: business.id,
            code: kDefaultLocationCode,
            name: 'Main',
            originDeviceId: Value(deviceId),
            createdAt: now,
            updatedAt: now,
          ),
        );
        createdLocation = true;
      } else if (!location.isActive) {
        // An older build, a DAO caller, or sync may have deactivated MAIN.
        // Restore it so the dashboard always has a default location.
        await _db.locationDao.reactivateLocation(location.id);
        location = await _db.locationDao.getById(location.id);
        if (location == null) {
          throw StateError('The default location disappeared during seeding.');
        }
      }

      return SeedResult(
        business: business,
        defaultLocation: location,
        deviceId: deviceId,
        createdBusiness: createdBusiness,
        createdLocation: createdLocation,
      );
    });
  }

  Future<String> _ensureDeviceId() async {
    final existing = await _db.syncStateDao.getValue(_deviceIdKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    final deviceId = newId();
    await _db.syncStateDao.setValue(_deviceIdKey, deviceId);
    return deviceId;
  }
}
