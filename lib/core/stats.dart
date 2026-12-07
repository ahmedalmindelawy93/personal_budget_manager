import '../data/database/app_database.dart';
import 'dates.dart';
import 'enums.dart';

enum StatsPeriod { day, week, month, year, custom }

/// Sums for a set of transactions. Deleted (Trash) rows are always ignored.
class Totals {
  const Totals({this.income = 0, this.expense = 0, this.incomeCount = 0, this.expenseCount = 0});

  final int income;
  final int expense;
  final int incomeCount;
  final int expenseCount;

  int get net => income - expense;
  int get count => incomeCount + expenseCount;
}

Totals computeTotals(Iterable<TransactionRow> txs) {
  var income = 0, expense = 0, ic = 0, ec = 0;
  for (final t in txs) {
    if (t.isDeleted) continue;
    if (t.type == TxType.income.name) {
      income += t.amount;
      ic++;
    } else if (t.type == TxType.expense.name) {
      expense += t.amount;
      ec++;
    }
  }
  return Totals(income: income, expense: expense, incomeCount: ic, expenseCount: ec);
}

Iterable<TransactionRow> inSpan(Iterable<TransactionRow> txs, DateSpan span) =>
    txs.where((t) => span.contains(t.transactionDate));

class CategoryTotal {
  const CategoryTotal(this.categoryId, this.amount, this.count);

  final int categoryId;
  final int amount;
  final int count;
}

/// Totals per category for one transaction type, largest first.
List<CategoryTotal> categoryTotals(Iterable<TransactionRow> txs, TxType type) {
  final sums = <int, int>{};
  final counts = <int, int>{};
  for (final t in txs) {
    if (t.isDeleted || t.type != type.name) continue;
    sums[t.categoryId] = (sums[t.categoryId] ?? 0) + t.amount;
    counts[t.categoryId] = (counts[t.categoryId] ?? 0) + 1;
  }
  final list = [
    for (final e in sums.entries) CategoryTotal(e.key, e.value, counts[e.key]!),
  ];
  list.sort((a, b) {
    final c = b.amount.compareTo(a.amount);
    return c != 0 ? c : a.categoryId.compareTo(b.categoryId);
  });
  return list;
}

/// The range for a statistics period around [anchor].
DateSpan spanFor(
  StatsPeriod period,
  DateTime anchor, {
  DateSpan? custom,
  int weekStart = DateTime.monday,
}) {
  final a = dateOnly(anchor);
  switch (period) {
    case StatsPeriod.day:
      return DateSpan(a, DateTime(a.year, a.month, a.day + 1));
    case StatsPeriod.week:
      final s = startOfWeek(a, weekStart);
      return DateSpan(s, DateTime(s.year, s.month, s.day + 7));
    case StatsPeriod.month:
      return DateSpan(DateTime(a.year, a.month, 1), DateTime(a.year, a.month + 1, 1));
    case StatsPeriod.year:
      return DateSpan(DateTime(a.year, 1, 1), DateTime(a.year + 1, 1, 1));
    case StatsPeriod.custom:
      return custom ?? DateSpan(DateTime(a.year, a.month, 1), DateTime(a.year, a.month + 1, 1));
  }
}

/// Moves the anchor one period forward (+1) or backward (-1).
DateTime shiftAnchor(StatsPeriod period, DateTime anchor, int direction) {
  final a = dateOnly(anchor);
  switch (period) {
    case StatsPeriod.day:
      return DateTime(a.year, a.month, a.day + direction);
    case StatsPeriod.week:
      return DateTime(a.year, a.month, a.day + 7 * direction);
    case StatsPeriod.month:
      return DateTime(a.year, a.month + direction, 1);
    case StatsPeriod.year:
      return DateTime(a.year + direction, 1, 1);
    case StatsPeriod.custom:
      return a;
  }
}

enum BucketUnit { threeHours, day, month, year }

BucketUnit bucketUnitFor(DateSpan span) {
  final d = span.days;
  if (d <= 1) return BucketUnit.threeHours;
  if (d <= 62) return BucketUnit.day;
  if (d <= 800) return BucketUnit.month;
  return BucketUnit.year;
}

class TimeBucket {
  const TimeBucket(this.start, this.end, this.income, this.expense);

  final DateTime start;
  final DateTime end;
  final int income;
  final int expense;
}

DateTime _bucketStart(DateSpan span, BucketUnit unit) {
  switch (unit) {
    case BucketUnit.threeHours:
    case BucketUnit.day:
      return span.start;
    case BucketUnit.month:
      return DateTime(span.start.year, span.start.month, 1);
    case BucketUnit.year:
      return DateTime(span.start.year, 1, 1);
  }
}

DateTime _nextBucket(DateTime s, BucketUnit unit) {
  switch (unit) {
    case BucketUnit.threeHours:
      return DateTime(s.year, s.month, s.day, s.hour + 3);
    case BucketUnit.day:
      return DateTime(s.year, s.month, s.day + 1);
    case BucketUnit.month:
      return DateTime(s.year, s.month + 1, 1);
    case BucketUnit.year:
      return DateTime(s.year + 1, 1, 1);
  }
}

/// Income / expense totals per time bucket across [span].
List<TimeBucket> buildBuckets(DateSpan span, Iterable<TransactionRow> txs, {BucketUnit? unit}) {
  final u = unit ?? bucketUnitFor(span);
  final relevant = [
    for (final t in txs)
      if (!t.isDeleted && span.contains(t.transactionDate)) t,
  ];
  final buckets = <TimeBucket>[];
  var start = _bucketStart(span, u);
  var guard = 0;
  while (start.isBefore(span.endExclusive) && guard < 1000) {
    guard++;
    final end = _nextBucket(start, u);
    var income = 0, expense = 0;
    for (final t in relevant) {
      final d = t.transactionDate;
      if (d.isBefore(start) || !d.isBefore(end)) continue;
      if (t.type == TxType.income.name) {
        income += t.amount;
      } else {
        expense += t.amount;
      }
    }
    buckets.add(TimeBucket(start, end, income, expense));
    start = end;
  }
  return buckets;
}
