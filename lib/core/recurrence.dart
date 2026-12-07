import 'dart:math' as math;

import 'dates.dart';
import 'enums.dart';

/// The n-th occurrence (n = 0 is [start] itself) of a schedule anchored at [start].
///
/// Occurrences are always computed from the anchor, never from the previous
/// occurrence, so a monthly schedule starting on Jan 31 produces
/// Jan 31, Feb 28/29, Mar 31, Apr 30 ... (day clamped to the month length).
DateTime occurrenceAt(DateTime start, Frequency f, int n) {
  switch (f) {
    case Frequency.daily:
      return DateTime(start.year, start.month, start.day + n);
    case Frequency.weekly:
      return DateTime(start.year, start.month, start.day + 7 * n);
    case Frequency.monthly:
      {
        final total = start.month - 1 + n;
        final y = start.year + total ~/ 12;
        final m = total % 12 + 1;
        return DateTime(y, m, math.min(start.day, daysInMonth(y, m)));
      }
    case Frequency.yearly:
      {
        final y = start.year + n;
        return DateTime(y, start.month, math.min(start.day, daysInMonth(y, start.month)));
      }
  }
}

/// First occurrence that is on or after [target] (date comparison).
DateTime firstOccurrenceOnOrAfter(DateTime start, Frequency f, DateTime target) {
  final s = dateOnly(start);
  final t = dateOnly(target);
  if (!t.isAfter(s)) return s;

  final dayDiff = t.difference(s).inDays;
  final monthDiff = (t.year - s.year) * 12 + (t.month - s.month);
  late int estimate;
  switch (f) {
    case Frequency.daily:
      estimate = dayDiff;
    case Frequency.weekly:
      estimate = dayDiff ~/ 7;
    case Frequency.monthly:
      estimate = monthDiff;
    case Frequency.yearly:
      estimate = t.year - s.year;
  }
  var n = math.max(0, estimate - 2);
  // `n` is a safe lower bound; walk forward to the first match.
  while (occurrenceAt(s, f, n).isBefore(t)) {
    n++;
  }
  return occurrenceAt(s, f, n);
}

/// First occurrence strictly after [date].
DateTime firstOccurrenceAfter(DateTime start, Frequency f, DateTime date) =>
    firstOccurrenceOnOrAfter(start, f, addDays(dateOnly(date), 1));
