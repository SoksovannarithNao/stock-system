import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/products.dart';

part 'product_dao.g.dart';

@DriftAccessor(tables: [Products])
class ProductDao extends DatabaseAccessor<AppDatabase> with _$ProductDaoMixin {
  ProductDao(super.db);

  Stream<int> watchActiveCount() {
    final count = products.id.count();
    final query = selectOnly(products)
      ..addColumns([count])
      ..where(products.deletedAt.isNull() & products.isActive.equals(true));

    return query.map((row) => row.read(count) ?? 0).watchSingle();
  }
}
