import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:personal_budget_manager/core/enums.dart';
import 'package:personal_budget_manager/data/database/app_database.dart';
import 'package:personal_budget_manager/data/repositories/category_repository.dart';
import 'package:personal_budget_manager/data/repositories/transaction_repository.dart';
import 'package:personal_budget_manager/data/services/recurring_service.dart';

class TestEnv {
  TestEnv._(this.db, this.tx, this.cats, this.recurring, this.food, this.groceries, this.rent, this.salary, this.freelance);

  final AppDatabase db;
  final TransactionRepository tx;
  final CategoryRepository cats;
  final RecurringService recurring;
  final int food;
  final int groceries; // subcategory of food
  final int rent;
  final int salary;
  final int freelance;

  static Future<TestEnv> create() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory(), seedDefaults: false);
    final cats = CategoryRepository(db);
    final tx = TransactionRepository(db);
    final food = await cats.createCategory(
        nameAr: 'الطعام', nameEn: 'Food', type: TxType.expense, icon: 'restaurant', color: 0xFFF97316);
    final rent = await cats.createCategory(
        nameAr: 'السكن', nameEn: 'Housing', type: TxType.expense, icon: 'home', color: 0xFF8B5CF6);
    final salary = await cats.createCategory(
        nameAr: 'الراتب', nameEn: 'Salary', type: TxType.income, icon: 'payments', color: 0xFF22C55E);
    final freelance = await cats.createCategory(
        nameAr: 'عمل حر', nameEn: 'Freelance', type: TxType.income, icon: 'laptop_mac', color: 0xFF3B82F6);
    final groceries = await cats.createSubcategory(categoryId: food, nameAr: 'مواد غذائية', nameEn: 'Groceries');
    return TestEnv._(db, tx, cats, RecurringService(db, tx), food, groceries, rent, salary, freelance);
  }

  Future<int> expense(int amount, DateTime date, {int? category, int? sub, String? notes}) => tx.create(
        TransactionInput(
          type: TxType.expense,
          amount: amount,
          categoryId: category ?? food,
          subcategoryId: sub,
          date: date,
          notes: notes,
        ),
        now: date,
      );

  Future<int> income(int amount, DateTime date, {int? category}) => tx.create(
        TransactionInput(type: TxType.income, amount: amount, categoryId: category ?? salary, date: date),
        now: date,
      );

  Future<void> close() => db.close();
}
