import 'package:flutter_test/flutter_test.dart';
import 'package:personal_budget_manager/core/enums.dart';
import 'package:personal_budget_manager/core/exceptions.dart';
import 'package:personal_budget_manager/data/database/app_database.dart';
import 'package:personal_budget_manager/data/repositories/transaction_repository.dart';
import 'package:personal_budget_manager/data/services/recurring_service.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.create());
  tearDown(() => env.close());

  RecurringInput monthly(DateTime start, {int amount = 1500000, DateTime? end, Frequency f = Frequency.monthly}) =>
      RecurringInput(
        amount: amount,
        categoryId: env.salary,
        frequency: f,
        startDate: start,
        endDate: end,
        notes: 'salary',
      );

  Future<List<TransactionRow>> generated() async =>
      (await env.tx.getActive()).where((t) => t.recurringId != null).toList()
        ..sort((a, b) => a.transactionDate.compareTo(b.transactionDate));

  test('generates due occurrences with correct dates and amounts', () async {
    final id = await env.recurring.create(monthly(DateTime(2026, 1, 15)), now: DateTime(2026, 1, 1));
    final n = await env.recurring.processDue(now: DateTime(2026, 3, 20));
    expect(n, 3);
    final rows = await generated();
    expect(rows.map((t) => t.transactionDate), [DateTime(2026, 1, 15), DateTime(2026, 2, 15), DateTime(2026, 3, 15)]);
    expect(rows.every((t) => t.amount == 1500000 && t.type == 'income' && t.recurringId == id), isTrue);
    expect(rows.first.notes, 'salary');

    final s = (await env.recurring.getById(id))!;
    expect(s.nextGenerationDate, DateTime(2026, 4, 15));
    expect(s.lastProcessedDate, DateTime(2026, 3, 15));
  });

  test('running again never creates duplicates', () async {
    await env.recurring.create(monthly(DateTime(2026, 1, 15)));
    await env.recurring.processDue(now: DateTime(2026, 3, 20));
    expect(await env.recurring.processDue(now: DateTime(2026, 3, 20)), 0);
    expect(await env.recurring.processDue(now: DateTime(2026, 3, 21)), 0);
    expect((await generated()).length, 3);
  });

  test('the database itself rejects a duplicate occurrence', () async {
    final id = await env.recurring.create(monthly(DateTime(2026, 1, 15)));
    await env.recurring.processDue(now: DateTime(2026, 1, 15));
    expect(
      () => env.tx.create(
        TransactionInput(type: TxType.income, amount: 1, categoryId: env.salary, date: DateTime(2026, 1, 15)),
        recurringId: id,
        occurrenceDate: DateTime(2026, 1, 15),
      ),
      throwsA(anything),
    );
    expect((await generated()).length, 1);
  });

  test('a duplicate is not regenerated even if the generated transaction is in the Trash', () async {
    await env.recurring.create(monthly(DateTime(2026, 1, 15)));
    await env.recurring.processDue(now: DateTime(2026, 1, 15));
    final tx = (await generated()).single;
    await env.tx.moveToTrash(tx.id);
    await env.recurring.processDue(now: DateTime(2026, 1, 20));
    expect((await generated()).length, 0);
    expect((await env.db.select(env.db.transactions).get()).length, 1);
  });

  test('never generates before the scheduled date', () async {
    await env.recurring.create(monthly(DateTime(2026, 6, 1)));
    expect(await env.recurring.processDue(now: DateTime(2026, 5, 31, 23, 59)), 0);
    expect(await env.recurring.processDue(now: DateTime(2026, 6, 1)), 1);
    expect(await env.recurring.processDue(now: DateTime(2026, 6, 30)), 0);
    expect(await env.recurring.processDue(now: DateTime(2026, 7, 1)), 1);
  });

  test('catches up on missed occurrences after a long absence', () async {
    await env.recurring.create(monthly(DateTime(2026, 1, 1), f: Frequency.weekly, amount: 10000));
    expect(await env.recurring.processDue(now: DateTime(2026, 12, 31)), 53);
    final rows = await generated();
    expect(rows.length, 53);
    expect(rows.last.transactionDate, DateTime(2026, 12, 31));
    // Each occurrence is exactly 7 days after the previous one.
    for (var i = 1; i < rows.length; i++) {
      expect(rows[i].transactionDate.difference(rows[i - 1].transactionDate).inDays, 7);
    }
  });

  test('month-end schedules clamp and recover the anchor day', () async {
    await env.recurring.create(monthly(DateTime(2026, 1, 31)));
    await env.recurring.processDue(now: DateTime(2026, 4, 30));
    expect((await generated()).map((t) => t.transactionDate),
        [DateTime(2026, 1, 31), DateTime(2026, 2, 28), DateTime(2026, 3, 31), DateTime(2026, 4, 30)]);
  });

  test('daily and yearly schedules', () async {
    await env.recurring.create(monthly(DateTime(2026, 3, 1), f: Frequency.daily, amount: 100));
    await env.recurring.processDue(now: DateTime(2026, 3, 10));
    expect((await generated()).length, 10);

    final e2 = await TestEnv.create();
    await e2.recurring.create(RecurringInput(
      amount: 5,
      categoryId: e2.salary,
      frequency: Frequency.yearly,
      startDate: DateTime(2024, 2, 29),
    ));
    await e2.recurring.processDue(now: DateTime(2026, 6, 1));
    expect((await e2.tx.getActive()).map((t) => t.transactionDate).toSet(),
        {DateTime(2024, 2, 29), DateTime(2025, 2, 28), DateTime(2026, 2, 28)});
    await e2.close();
  });

  test('end date stops generation', () async {
    final id = await env.recurring.create(
      monthly(DateTime(2026, 3, 1), f: Frequency.daily, amount: 100, end: DateTime(2026, 3, 5)),
    );
    expect(await env.recurring.processDue(now: DateTime(2026, 3, 31)), 5);
    expect(await env.recurring.processDue(now: DateTime(2026, 4, 30)), 0);
    expect(RecurringService.hasEnded((await env.recurring.getById(id))!), isTrue);
    expect((await generated()).last.transactionDate, DateTime(2026, 3, 5));
  });

  test('pause stops generation and resume skips the paused period', () async {
    final id = await env.recurring.create(monthly(DateTime(2026, 1, 10)));
    await env.recurring.processDue(now: DateTime(2026, 1, 10));
    await env.recurring.pause(id);
    expect(await env.recurring.processDue(now: DateTime(2026, 4, 10)), 0);
    expect((await generated()).length, 1);

    await env.recurring.resume(id, now: DateTime(2026, 4, 5));
    final s = (await env.recurring.getById(id))!;
    expect(s.status, 'active');
    expect(s.nextGenerationDate, DateTime(2026, 4, 10));
    expect(await env.recurring.processDue(now: DateTime(2026, 4, 10)), 1);
    expect((await generated()).map((t) => t.transactionDate), [DateTime(2026, 1, 10), DateTime(2026, 4, 10)]);
    expect((await env.recurring.getById(id))!.nextGenerationDate, DateTime(2026, 5, 10));
  });

  test('resuming before the next due date keeps it', () async {
    final id = await env.recurring.create(monthly(DateTime(2026, 1, 10)));
    await env.recurring.processDue(now: DateTime(2026, 1, 10));
    await env.recurring.pause(id);
    await env.recurring.resume(id, now: DateTime(2026, 1, 12));
    expect((await env.recurring.getById(id))!.nextGenerationDate, DateTime(2026, 2, 10));
  });

  test('cancel stops generation and keeps generated transactions', () async {
    final id = await env.recurring.create(monthly(DateTime(2026, 1, 10)));
    await env.recurring.processDue(now: DateTime(2026, 2, 15));
    await env.recurring.cancel(id);
    expect(await env.recurring.processDue(now: DateTime(2026, 8, 1)), 0);
    expect((await generated()).length, 2);
    expect((await env.recurring.getById(id))!.status, 'cancelled');
    expect(
      () => env.recurring.update(id, monthly(DateTime(2026, 1, 10))),
      throwsA(isA<BudgetException>().having((e) => e.code, 'code', 'scheduleCancelled')),
    );
    await env.recurring.resume(id); // no effect on cancelled schedules
    expect((await env.recurring.getById(id))!.status, 'cancelled');
  });

  test('editing the amount affects only future occurrences', () async {
    final id = await env.recurring.create(monthly(DateTime(2026, 1, 10), amount: 1000));
    await env.recurring.processDue(now: DateTime(2026, 2, 15));
    await env.recurring.update(id, monthly(DateTime(2026, 1, 10), amount: 2000));
    await env.recurring.processDue(now: DateTime(2026, 4, 15));
    expect((await generated()).map((t) => t.amount), [1000, 1000, 2000, 2000]);
  });

  test('changing the frequency continues after the last processed date without duplicates', () async {
    final id = await env.recurring.create(monthly(DateTime(2026, 1, 1)));
    await env.recurring.processDue(now: DateTime(2026, 1, 1));
    await env.recurring.update(id, monthly(DateTime(2026, 1, 1), f: Frequency.weekly));
    expect((await env.recurring.getById(id))!.nextGenerationDate, DateTime(2026, 1, 8));
    expect(await env.recurring.processDue(now: DateTime(2026, 1, 20)), 2);
    expect((await generated()).map((t) => t.transactionDate),
        [DateTime(2026, 1, 1), DateTime(2026, 1, 8), DateTime(2026, 1, 15)]);
  });

  test('moving the start date later does not generate early', () async {
    final id = await env.recurring.create(monthly(DateTime(2026, 1, 1)));
    await env.recurring.processDue(now: DateTime(2026, 1, 1));
    await env.recurring.update(id, monthly(DateTime(2026, 3, 1)));
    expect(await env.recurring.processDue(now: DateTime(2026, 2, 15)), 0);
    expect(await env.recurring.processDue(now: DateTime(2026, 3, 1)), 1);
    expect((await generated()).length, 2);
  });

  test('generated transactions are audited and count in balances', () async {
    await env.recurring.create(monthly(DateTime(2026, 1, 1), amount: 700));
    await env.recurring.processDue(now: DateTime(2026, 2, 1));
    final rows = await generated();
    final history = await env.tx.getHistory(rows.first.id);
    expect(history.single.action, 'generated');
    expect(history.single.details, contains('recurringId'));
    expect(rows.fold<int>(0, (s, t) => s + t.amount), 1400);
  });

  test('validation', () async {
    expect(
      () => env.recurring.create(RecurringInput(
        amount: 10,
        categoryId: env.food,
        frequency: Frequency.monthly,
        startDate: DateTime(2026, 1, 1),
      )),
      throwsA(isA<BudgetException>().having((e) => e.code, 'code', 'categoryTypeMismatch')),
    );
    expect(
      () => env.recurring.create(monthly(DateTime(2026, 5, 1), end: DateTime(2026, 4, 1))),
      throwsA(isA<BudgetException>().having((e) => e.code, 'code', 'scheduleInvalidDates')),
    );
    expect(
      () => env.recurring.create(monthly(DateTime(2026, 5, 1), amount: 0)),
      throwsA(isA<BudgetException>().having((e) => e.code, 'code', 'amountInvalid')),
    );
  });
}
