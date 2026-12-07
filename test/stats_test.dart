import 'package:flutter_test/flutter_test.dart';
import 'package:personal_budget_manager/core/dates.dart';
import 'package:personal_budget_manager/core/enums.dart';
import 'package:personal_budget_manager/core/stats.dart';
import 'package:personal_budget_manager/models/tx_view.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  setUp(() async {
    env = await TestEnv.create();
    await env.income(1000000, DateTime(2026, 11, 28, 9)); // previous month
    await env.expense(250000, DateTime(2026, 11, 30, 20));
    await env.income(1500000, DateTime(2026, 12, 1, 8));
    await env.income(200000, DateTime(2026, 12, 3, 12), category: env.freelance);
    await env.expense(100000, DateTime(2026, 12, 2, 13), sub: env.groceries);
    await env.expense(450000, DateTime(2026, 12, 5, 18), category: env.rent);
    await env.expense(50000, DateTime(2026, 12, 7, 23, 59));
  });
  tearDown(() => env.close());

  test('income, expense and overall balance', () async {
    final t = computeTotals(await env.tx.getActive());
    expect(t.income, 2700000);
    expect(t.expense, 850000);
    expect(t.net, 1850000);
    expect(t.incomeCount, 3);
    expect(t.expenseCount, 4);
    expect(t.count, 7);
  });

  test('monthly summary only includes that month', () async {
    final rows = await env.tx.getActive();
    final dec = computeTotals(inSpan(rows, spanFor(StatsPeriod.month, DateTime(2026, 12, 15))));
    expect(dec.income, 1700000);
    expect(dec.expense, 600000);
    expect(dec.net, 1100000);
    final nov = computeTotals(inSpan(rows, spanFor(StatsPeriod.month, DateTime(2026, 11, 1))));
    expect(nov.income, 1000000);
    expect(nov.expense, 250000);
  });

  test('daily, weekly and yearly spans', () async {
    final rows = await env.tx.getActive();
    expect(computeTotals(inSpan(rows, spanFor(StatsPeriod.day, DateTime(2026, 12, 2)))).expense, 100000);
    // Week Mon 30 Nov .. Sun 6 Dec
    final week = computeTotals(inSpan(rows, spanFor(StatsPeriod.week, DateTime(2026, 12, 3))));
    expect(week.expense, 250000 + 100000 + 450000);
    expect(week.income, 1500000 + 200000);
    // Arabic weeks start on Saturday: Sat 5 Dec .. Fri 11 Dec
    final arWeek = spanFor(StatsPeriod.week, DateTime(2026, 12, 7), weekStart: DateTime.saturday);
    expect(arWeek.start, DateTime(2026, 12, 5));
    expect(computeTotals(inSpan(rows, arWeek)).expense, 500000);
    final year = computeTotals(inSpan(rows, spanFor(StatsPeriod.year, DateTime(2026, 6, 1))));
    expect(year.net, 1850000);
  });

  test('custom ranges include the last day through 23:59', () async {
    final rows = await env.tx.getActive();
    final span = DateSpan(DateTime(2026, 12, 5), DateTime(2026, 12, 8)); // 5..7 inclusive
    final t = computeTotals(inSpan(rows, span));
    expect(t.expense, 500000); // includes the 23:59 expense on the 7th
    expect(t.income, 0);
  });

  test('category statistics are sorted and complete', () async {
    final rows = await env.tx.getActive();
    final exp = categoryTotals(rows, TxType.expense);
    expect(exp.map((e) => e.categoryId), [env.rent, env.food]);
    expect(exp.first.amount, 450000);
    expect(exp.last.amount, 250000 + 100000 + 50000);
    expect(exp.last.count, 3);
    final inc = categoryTotals(rows, TxType.income);
    expect(inc.first.categoryId, env.salary);
    expect(inc.first.amount, 2500000);
    expect(inc.last.amount, 200000);
  });

  test('time buckets add up to the period totals', () async {
    final rows = await env.tx.getActive();
    final span = spanFor(StatsPeriod.month, DateTime(2026, 12, 1));
    final buckets = buildBuckets(span, rows);
    expect(buckets.length, 31);
    expect(buckets.fold<int>(0, (s, b) => s + b.income), 1700000);
    expect(buckets.fold<int>(0, (s, b) => s + b.expense), 600000);
    expect(buckets[1].expense, 100000); // 2 Dec

    final year = buildBuckets(spanFor(StatsPeriod.year, DateTime(2026, 1, 1)), rows);
    expect(year.length, 12);
    expect(year[10].income, 1000000); // November
    expect(year[11].income, 1700000); // December
    expect(buildBuckets(spanFor(StatsPeriod.day, DateTime(2026, 12, 7)), rows).length, 8);
  });

  test('Trash is excluded from every statistic', () async {
    final all = await env.tx.getActive();
    final big = all.firstWhere((t) => t.amount == 450000);
    await env.tx.moveToTrash(big.id);
    final rows = await env.tx.getActive();
    expect(computeTotals(rows).expense, 400000);
    expect(categoryTotals(rows, TxType.expense).any((c) => c.categoryId == env.rent), isFalse);
    // Even if a deleted row were passed in, it is ignored.
    final deleted = (await env.tx.getById(big.id))!;
    expect(computeTotals([...rows, deleted]).expense, 400000);
  });

  test('filters combine type, category, subcategory, range and search', () async {
    final cats = {for (final c in await env.cats.getCategories()) c.id: c};
    final subs = {for (final s in await env.cats.getSubcategories(env.food)) s.id: s};
    final views = buildViews(await env.tx.getActive(), cats, subs);
    expect(applyFilter(views, const TxFilter(type: TxType.income)).length, 3);
    expect(applyFilter(views, TxFilter(categoryId: env.food)).length, 3);
    expect(applyFilter(views, TxFilter(subcategoryId: env.groceries)).length, 1);
    expect(applyFilter(views, const TxFilter(query: 'housing')).length, 1);
    expect(applyFilter(views, const TxFilter(query: 'السكن')).length, 1);
    expect(applyFilter(views, const TxFilter(query: '450,000')).length, 1);
    expect(
      applyFilter(views, TxFilter(type: TxType.expense, span: DateSpan(DateTime(2026, 12, 1), DateTime(2026, 12, 4)))).length,
      1,
    );
  });

  test('integer arithmetic stays exact for very large amounts', () async {
    final e = await TestEnv.create();
    for (var i = 0; i < 100; i++) {
      await e.income(999999999999, DateTime(2026, 1, 1));
    }
    expect(computeTotals(await e.tx.getActive()).income, 99999999999900);
    await e.close();
  });
}
