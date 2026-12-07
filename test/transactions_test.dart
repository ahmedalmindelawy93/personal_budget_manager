import 'package:flutter_test/flutter_test.dart';
import 'package:personal_budget_manager/core/enums.dart';
import 'package:personal_budget_manager/core/exceptions.dart';
import 'package:personal_budget_manager/core/stats.dart';
import 'package:personal_budget_manager/data/repositories/transaction_repository.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.create());
  tearDown(() => env.close());

  Future<Totals> totals() async => computeTotals(await env.tx.getActive());

  group('creation', () {
    test('stores a valid transaction and logs it', () async {
      final id = await env.expense(15000, DateTime(2026, 3, 5, 14, 30), sub: env.groceries, notes: '  milk  ');
      final row = (await env.tx.getById(id))!;
      expect(row.amount, 15000);
      expect(row.type, 'expense');
      expect(row.notes, 'milk');
      expect(row.subcategoryId, env.groceries);
      expect(row.isDeleted, isFalse);

      final history = await env.tx.getHistory(id);
      expect(history.length, 1);
      expect(history.single.action, 'created');
      expect(history.single.newValues, contains('15000'));
    });

    test('subcategory and notes are optional', () async {
      final id = await env.income(1000000, DateTime(2026, 3, 1));
      final row = (await env.tx.getById(id))!;
      expect(row.subcategoryId, isNull);
      expect(row.notes, isNull);
    });

    test('rejects zero, negative and absurd amounts', () async {
      for (final bad in [0, -5, 1000000000000000]) {
        expect(
          () => env.expense(bad, DateTime(2026, 3, 1)),
          throwsA(isA<BudgetException>().having((e) => e.code, 'code', 'amountInvalid')),
        );
      }
      expect(await env.tx.getActive(), isEmpty);
    });

    test('rejects a category of the wrong type', () async {
      expect(
        () => env.tx.create(
          TransactionInput(type: TxType.income, amount: 10, categoryId: env.food, date: DateTime(2026, 1, 1)),
        ),
        throwsA(isA<BudgetException>().having((e) => e.code, 'code', 'categoryTypeMismatch')),
      );
    });

    test('rejects a subcategory from another category', () async {
      expect(
        () => env.expense(10, DateTime(2026, 1, 1), category: env.rent, sub: env.groceries),
        throwsA(isA<BudgetException>().having((e) => e.code, 'code', 'subcategoryMismatch')),
      );
    });

    test('rejects unknown categories', () async {
      expect(
        () => env.expense(10, DateTime(2026, 1, 1), category: 9999),
        throwsA(isA<BudgetException>().having((e) => e.code, 'code', 'categoryRequired')),
      );
    });

    test('failed creation leaves no partial data', () async {
      try {
        await env.expense(0, DateTime(2026, 1, 1));
      } catch (_) {}
      expect(await env.db.select(env.db.transactionHistory).get(), isEmpty);
    });
  });

  group('editing', () {
    test('updates values and records old and new values', () async {
      final id = await env.expense(5000, DateTime(2026, 3, 5, 10, 0), notes: 'tea');
      await env.tx.update(
        id,
        TransactionInput(
          type: TxType.expense,
          amount: 7500,
          categoryId: env.rent,
          date: DateTime(2026, 3, 6, 11, 0),
          notes: 'rent part',
        ),
        now: DateTime(2026, 3, 7),
      );
      final row = (await env.tx.getById(id))!;
      expect(row.amount, 7500);
      expect(row.categoryId, env.rent);
      expect(row.updatedAt, DateTime(2026, 3, 7));

      final history = await env.tx.getHistory(id);
      expect(history.map((h) => h.action), ['updated', 'created']);
      final upd = history.first;
      expect(upd.oldValues, contains('5000'));
      expect(upd.newValues, contains('7500'));
      expect(upd.oldValues, contains('Food'));
      expect(upd.newValues, contains('Housing'));
    });

    test('a no-op edit does not create history', () async {
      final date = DateTime(2026, 3, 5, 10, 0);
      final id = await env.expense(5000, date);
      await env.tx.update(
        id,
        TransactionInput(type: TxType.expense, amount: 5000, categoryId: env.food, date: date),
      );
      expect((await env.tx.getHistory(id)).length, 1);
    });

    test('balance follows edits', () async {
      await env.income(100000, DateTime(2026, 3, 1));
      final id = await env.expense(30000, DateTime(2026, 3, 2));
      expect((await totals()).net, 70000);
      await env.tx.update(
        id,
        TransactionInput(type: TxType.expense, amount: 40000, categoryId: env.food, date: DateTime(2026, 3, 2)),
      );
      expect((await totals()).net, 60000);
    });

    test('a transaction in the Trash cannot be edited', () async {
      final id = await env.expense(1000, DateTime(2026, 3, 2));
      await env.tx.moveToTrash(id);
      expect(
        () => env.tx.update(
          id,
          TransactionInput(type: TxType.expense, amount: 2, categoryId: env.food, date: DateTime(2026, 3, 2)),
        ),
        throwsA(isA<BudgetException>()),
      );
    });
  });

  group('trash', () {
    test('deleted transactions leave balances and statistics but keep all data', () async {
      await env.income(100000, DateTime(2026, 3, 1));
      final id = await env.expense(30000, DateTime(2026, 3, 2), sub: env.groceries, notes: 'keep me');
      expect((await totals()).net, 70000);

      await env.tx.moveToTrash(id, now: DateTime(2026, 3, 3));
      expect((await totals()).net, 100000);
      expect((await totals()).expense, 0);
      expect(categoryTotals(await env.tx.getActive(), TxType.expense), isEmpty);

      final row = (await env.tx.getById(id))!;
      expect(row.isDeleted, isTrue);
      expect(row.deletedAt, DateTime(2026, 3, 3));
      expect(row.amount, 30000);
      expect(row.notes, 'keep me');
      expect(row.subcategoryId, env.groceries);
    });

    test('restore brings the transaction back with its history intact', () async {
      final id = await env.expense(30000, DateTime(2026, 3, 2));
      await env.tx.moveToTrash(id);
      await env.tx.restore(id);
      expect((await totals()).expense, 30000);
      final row = (await env.tx.getById(id))!;
      expect(row.isDeleted, isFalse);
      expect(row.deletedAt, isNull);
      expect((await env.tx.getHistory(id)).map((h) => h.action), ['restored', 'deleted', 'created']);
    });

    test('cannot trash twice or restore an active transaction', () async {
      final id = await env.expense(1000, DateTime(2026, 3, 2));
      expect(() => env.tx.restore(id), throwsA(isA<BudgetException>()));
      await env.tx.moveToTrash(id);
      expect(() => env.tx.moveToTrash(id), throwsA(isA<BudgetException>()));
    });

    test('permanent delete requires the Trash and keeps the audit history', () async {
      final id = await env.expense(1000, DateTime(2026, 3, 2));
      expect(() => env.tx.deletePermanently(id), throwsA(isA<BudgetException>()));
      await env.tx.moveToTrash(id);
      await env.tx.deletePermanently(id);
      expect(await env.tx.getById(id), isNull);
      final history = await env.tx.getHistory(id);
      expect(history.map((h) => h.action), ['permanentlyDeleted', 'deleted', 'created']);
      expect(history.first.oldValues, contains('1000'));
    });

    test('empty trash removes only deleted transactions', () async {
      final keep = await env.expense(1000, DateTime(2026, 3, 2));
      final a = await env.expense(2000, DateTime(2026, 3, 3));
      final b = await env.income(3000, DateTime(2026, 3, 4));
      await env.tx.moveToTrash(a);
      await env.tx.moveToTrash(b);
      expect(await env.tx.emptyTrash(), 2);
      expect(await env.tx.getById(keep), isNotNull);
      expect(await env.tx.getById(a), isNull);
      expect(await env.tx.getById(b), isNull);
    });
  });

  group('categories', () {
    test('a category with records can not be deleted, only deactivated', () async {
      await env.expense(1000, DateTime(2026, 3, 2));
      expect(
        () => env.cats.deleteCategory(env.food),
        throwsA(isA<BudgetException>().having((e) => e.code, 'code', 'categoryInUse')),
      );
      await env.cats.setCategoryActive(env.food, false);
      expect((await env.cats.getCategory(env.food))!.isActive, isFalse);
    });

    test('a category in the Trash still blocks deletion', () async {
      final id = await env.expense(1000, DateTime(2026, 3, 2));
      await env.tx.moveToTrash(id);
      expect(() => env.cats.deleteCategory(env.food), throwsA(isA<BudgetException>()));
    });

    test('an unused category can be deleted together with its subcategories', () async {
      await env.cats.deleteCategory(env.food);
      expect(await env.cats.getCategory(env.food), isNull);
      expect(await env.cats.getSubcategories(env.food), isEmpty);
    });

    test('used subcategory cannot be deleted', () async {
      await env.expense(1000, DateTime(2026, 3, 2), sub: env.groceries);
      expect(() => env.cats.deleteSubcategory(env.groceries), throwsA(isA<BudgetException>()));
    });

    test('names are required in both languages', () async {
      expect(
        () => env.cats.createCategory(
            nameAr: ' ', nameEn: 'X', type: TxType.expense, icon: 'category', color: 0xFF000000),
        throwsA(isA<BudgetException>()),
      );
    });
  });
}
