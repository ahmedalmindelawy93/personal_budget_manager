import 'package:drift/drift.dart';

import '../../core/enums.dart';
import '../../core/exceptions.dart';
import '../database/app_database.dart';

class CategoryRepository {
  CategoryRepository(this.db);

  final AppDatabase db;

  Stream<List<CategoryRow>> watchCategories() =>
      (db.select(db.categories)..orderBy([(c) => OrderingTerm.asc(c.id)])).watch();

  Stream<List<SubcategoryRow>> watchSubcategories() =>
      (db.select(db.subcategories)..orderBy([(s) => OrderingTerm.asc(s.id)])).watch();

  Future<List<CategoryRow>> getCategories() =>
      (db.select(db.categories)..orderBy([(c) => OrderingTerm.asc(c.id)])).get();

  Future<List<SubcategoryRow>> getSubcategories(int categoryId) => (db.select(db.subcategories)
        ..where((s) => s.categoryId.equals(categoryId))
        ..orderBy([(s) => OrderingTerm.asc(s.id)]))
      .get();

  Future<CategoryRow?> getCategory(int id) =>
      (db.select(db.categories)..where((c) => c.id.equals(id))).getSingleOrNull();

  Future<int> createCategory({
    required String nameAr,
    required String nameEn,
    required TxType type,
    required String icon,
    required int color,
  }) {
    final ar = nameAr.trim();
    final en = nameEn.trim();
    if (ar.isEmpty || en.isEmpty) throw const BudgetException('nameRequired');
    return db.into(db.categories).insert(
          CategoriesCompanion.insert(
            nameAr: ar,
            nameEn: en,
            type: type.name,
            icon: icon,
            color: color,
          ),
        );
  }

  /// The category type can never change after creation (it would corrupt the
  /// meaning of existing transactions).
  Future<void> updateCategory(
    int id, {
    required String nameAr,
    required String nameEn,
    required String icon,
    required int color,
    required bool isActive,
  }) async {
    final ar = nameAr.trim();
    final en = nameEn.trim();
    if (ar.isEmpty || en.isEmpty) throw const BudgetException('nameRequired');
    await (db.update(db.categories)..where((c) => c.id.equals(id))).write(
      CategoriesCompanion(
        nameAr: Value(ar),
        nameEn: Value(en),
        icon: Value(icon),
        color: Value(color),
        isActive: Value(isActive),
      ),
    );
  }

  Future<void> setCategoryActive(int id, bool active) async {
    await (db.update(db.categories)..where((c) => c.id.equals(id)))
        .write(CategoriesCompanion(isActive: Value(active)));
  }

  /// A category that is referenced by any transaction (including Trash) or
  /// recurring schedule can never be deleted - it can only be deactivated.
  Future<void> deleteCategory(int id) {
    return db.transaction(() async {
      final usedByTx =
          await (db.select(db.transactions)..where((t) => t.categoryId.equals(id))..limit(1)).get();
      final usedByRecurring = await (db.select(db.recurringIncomes)
            ..where((r) => r.categoryId.equals(id))
            ..limit(1))
          .get();
      if (usedByTx.isNotEmpty || usedByRecurring.isNotEmpty) {
        throw const BudgetException('categoryInUse');
      }
      await (db.delete(db.subcategories)..where((s) => s.categoryId.equals(id))).go();
      await (db.delete(db.categories)..where((c) => c.id.equals(id))).go();
    });
  }

  Future<int> createSubcategory({
    required int categoryId,
    required String nameAr,
    required String nameEn,
  }) {
    final ar = nameAr.trim();
    final en = nameEn.trim();
    if (ar.isEmpty || en.isEmpty) throw const BudgetException('nameRequired');
    return db.into(db.subcategories).insert(
          SubcategoriesCompanion.insert(categoryId: categoryId, nameAr: ar, nameEn: en),
        );
  }

  Future<void> updateSubcategory(
    int id, {
    required String nameAr,
    required String nameEn,
    required bool isActive,
  }) async {
    final ar = nameAr.trim();
    final en = nameEn.trim();
    if (ar.isEmpty || en.isEmpty) throw const BudgetException('nameRequired');
    await (db.update(db.subcategories)..where((s) => s.id.equals(id))).write(
      SubcategoriesCompanion(nameAr: Value(ar), nameEn: Value(en), isActive: Value(isActive)),
    );
  }

  Future<void> setSubcategoryActive(int id, bool active) async {
    await (db.update(db.subcategories)..where((s) => s.id.equals(id)))
        .write(SubcategoriesCompanion(isActive: Value(active)));
  }

  Future<void> deleteSubcategory(int id) {
    return db.transaction(() async {
      final usedByTx = await (db.select(db.transactions)
            ..where((t) => t.subcategoryId.equals(id))
            ..limit(1))
          .get();
      final usedByRecurring = await (db.select(db.recurringIncomes)
            ..where((r) => r.subcategoryId.equals(id))
            ..limit(1))
          .get();
      if (usedByTx.isNotEmpty || usedByRecurring.isNotEmpty) {
        throw const BudgetException('subcategoryInUse');
      }
      await (db.delete(db.subcategories)..where((s) => s.id.equals(id))).go();
    });
  }
}
