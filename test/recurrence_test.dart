import 'package:flutter_test/flutter_test.dart';
import 'package:personal_budget_manager/core/enums.dart';
import 'package:personal_budget_manager/core/recurrence.dart';

void main() {
  group('occurrenceAt', () {
    test('daily and weekly', () {
      final s = DateTime(2026, 1, 30);
      expect(occurrenceAt(s, Frequency.daily, 3), DateTime(2026, 2, 2));
      expect(occurrenceAt(s, Frequency.weekly, 2), DateTime(2026, 2, 13));
    });

    test('monthly clamps to the end of short months but returns to the anchor day', () {
      final s = DateTime(2026, 1, 31);
      expect(occurrenceAt(s, Frequency.monthly, 1), DateTime(2026, 2, 28));
      expect(occurrenceAt(s, Frequency.monthly, 2), DateTime(2026, 3, 31));
      expect(occurrenceAt(s, Frequency.monthly, 3), DateTime(2026, 4, 30));
      expect(occurrenceAt(s, Frequency.monthly, 13), DateTime(2027, 2, 28));
    });

    test('yearly handles leap days', () {
      final s = DateTime(2024, 2, 29);
      expect(occurrenceAt(s, Frequency.yearly, 1), DateTime(2025, 2, 28));
      expect(occurrenceAt(s, Frequency.yearly, 4), DateTime(2028, 2, 29));
    });
  });

  group('firstOccurrenceOnOrAfter', () {
    test('returns the start when the target is not later', () {
      expect(firstOccurrenceOnOrAfter(DateTime(2026, 5, 10), Frequency.monthly, DateTime(2026, 1, 1)),
          DateTime(2026, 5, 10));
    });

    test('finds the next monthly occurrence', () {
      final s = DateTime(2026, 1, 15);
      expect(firstOccurrenceOnOrAfter(s, Frequency.monthly, DateTime(2026, 3, 15)), DateTime(2026, 3, 15));
      expect(firstOccurrenceOnOrAfter(s, Frequency.monthly, DateTime(2026, 3, 16)), DateTime(2026, 4, 15));
    });

    test('firstOccurrenceAfter is strictly later', () {
      final s = DateTime(2026, 1, 1);
      expect(firstOccurrenceAfter(s, Frequency.weekly, DateTime(2026, 1, 8)), DateTime(2026, 1, 15));
      expect(firstOccurrenceAfter(s, Frequency.daily, DateTime(2026, 1, 8)), DateTime(2026, 1, 9));
    });

    test('works across many years', () {
      expect(firstOccurrenceOnOrAfter(DateTime(2000, 1, 1), Frequency.daily, DateTime(2026, 12, 7)),
          DateTime(2026, 12, 7));
      expect(firstOccurrenceOnOrAfter(DateTime(2000, 3, 31), Frequency.monthly, DateTime(2026, 12, 7)),
          DateTime(2026, 12, 31));
    });
  });
}
