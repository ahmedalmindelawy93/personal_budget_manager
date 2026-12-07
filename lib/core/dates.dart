DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// SQLite (via Drift) stores DateTime with second precision.
DateTime truncateToSecond(DateTime d) =>
    DateTime.fromMillisecondsSinceEpoch(d.millisecondsSinceEpoch - d.millisecondsSinceEpoch % 1000);

/// Start of the week containing [d]; [weekStart] uses DateTime.monday..DateTime.sunday.
DateTime startOfWeek(DateTime d, int weekStart) {
  final diff = (d.weekday - weekStart + 7) % 7;
  return DateTime(d.year, d.month, d.day - diff);
}

/// A half-open time range [start, endExclusive).
class DateSpan {
  const DateSpan(this.start, this.endExclusive);

  final DateTime start;
  final DateTime endExclusive;

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(endExclusive);

  /// Whole days covered (DST-safe).
  int get days {
    final hours = endExclusive.difference(start).inHours;
    final d = (hours + 12) ~/ 24;
    return d < 1 ? 1 : d;
  }

  /// Inclusive last day (date only).
  DateTime get lastDay => addDays(endExclusive, -1);

  @override
  bool operator ==(Object other) =>
      other is DateSpan && other.start == start && other.endExclusive == endExclusive;

  @override
  int get hashCode => Object.hash(start, endExclusive);
}
