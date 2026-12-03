import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/businesses.dart';

part 'business_dao.g.dart';

@DriftAccessor(tables: [Businesses])
class BusinessDao extends DatabaseAccessor<AppDatabase>
    with _$BusinessDaoMixin {
  BusinessDao(super.db);

  Future<Business?> getFirst() {
    return (select(businesses)
          ..orderBy([
            (business) => OrderingTerm.asc(business.createdAt),
            (business) => OrderingTerm.asc(business.id),
          ])
          ..limit(1))
        .getSingleOrNull();
  }

  Stream<Business?> watchFirst() {
    return (select(businesses)
          ..orderBy([
            (business) => OrderingTerm.asc(business.createdAt),
            (business) => OrderingTerm.asc(business.id),
          ])
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<Business> insertBusiness(BusinessesCompanion entry) {
    return into(businesses).insertReturning(entry);
  }
}
