import 'package:drift/drift.dart';

import '../../core/constants.dart';
import '../../core/dates.dart';
import '../../core/enums.dart';
import '../../core/exceptions.dart';
import '../../core/recurrence.dart';
import '../database/app_database.dart';
import '../repositories/transaction_repository.dart';

class RecurringInput {
  const RecurringInput({
    required this.amount,
    required this.categoryId,
    this.subcategoryId,
    this.notes,
    required this.frequency,
    required this.startDate,
    this.endDate,
  });

  final int amount;
  final int categoryId;
  final int? subcategoryId;
  final String? notes;
  final Frequency frequency;
  final DateTime startDate;
  final DateTime? endDate;
}

/// Recurring income schedules and the generator that turns due occurrences
/// into ordinary income transactions.
///
/// Reliability rules:
///  * `nextGenerationDate` always points at the first occurrence that has NOT
///    been processed; it only moves forward when a transaction was written.
///  * `transactions(recurringId, occurrenceDate)` is UNIQUE, and the generator
///    also checks for an existing row, so an occurrence can never be doubled.
///  * Everything for one run happens in a single database transaction.
///  * Nothing is generated for a future date, after the end date, or while the
///    schedule is paused/cancelled.
class RecurringService {
  RecurringService(this.db, this.transactions);

  final AppDatabase db;
  final TransactionRepository transactions;

  /// Safety valve: occurrences processed per schedule in one run.
  static const int maxPerRun = 5000;

  Stream<List<RecurringRow>> watchAll() =>
      (db.select(db.recurringIncomes)..orderBy([(r) => OrderingTerm.desc(r.id)])).watch();

  Future<List<RecurringRow>> getAll() =>
      (db.select(db.recurringIncomes)..orderBy([(r) => OrderingTerm.asc(r.id)])).get();

  Future<RecurringRow?> getById(int id) =>
      (db.select(db.recurringIncomes)..where((r) => r.id.equals(id))).getSingleOrNull();

  /// True when the schedule has no more occurrences (past its end date).
  static bool hasEnded(RecurringRow r) {
    final end = r.endDate;
    return end != null && dateOnly(r.nextGenerationDate).isAfter(dateOnly(end));
  }

  Future<int> create(RecurringInput input, {DateTime? now}) {
    return db.transaction(() async {
      await _validate(input);
      final start = dateOnly(input.startDate);
      final end = input.endDate == null ? null : dateOnly(input.endDate!);
      final ts = truncateToSecond(now ?? DateTime.now());
      return db.into(db.recurringIncomes).insert(
            RecurringIncomesCompanion.insert(
              amount: input.amount,
              categoryId: input.categoryId,
              subcategoryId: Value(input.subcategoryId),
              notes: Value(_clean(input.notes)),
              frequency: input.frequency.name,
              startDate: start,
              endDate: Value(end),
              nextGenerationDate: start,
              status: ScheduleStatus.active.name,
              createdAt: ts,
              updatedAt: ts,
            ),
          );
    });
  }

  /// Edits a schedule. Transactions that were already generated are never
  /// touched. If the start date or frequency changes, the next occurrence is
  /// recalculated so it lies after the last processed one (no duplicates, no
  /// regeneration of past occurrences).
  Future<void> update(int id, RecurringInput input, {DateTime? now}) {
    return db.transaction(() async {
      final row = await getById(id);
      if (row == null) throw const BudgetException('scheduleNotFound');
      if (row.status == ScheduleStatus.cancelled.name) {
        throw const BudgetException('scheduleCancelled');
      }
      await _validate(input);

      final start = dateOnly(input.startDate);
      final end = input.endDate == null ? null : dateOnly(input.endDate!);
      final scheduleChanged = row.frequency != input.frequency.name || row.startDate != start;

      var next = row.nextGenerationDate;
      if (scheduleChanged) {
        final last = row.lastProcessedDate;
        next = last == null ? start : firstOccurrenceAfter(start, input.frequency, last);
      }

      await (db.update(db.recurringIncomes)..where((r) => r.id.equals(id))).write(
        RecurringIncomesCompanion(
          amount: Value(input.amount),
          categoryId: Value(input.categoryId),
          subcategoryId: Value(input.subcategoryId),
          notes: Value(_clean(input.notes)),
          frequency: Value(input.frequency.name),
          startDate: Value(start),
          endDate: Value(end),
          nextGenerationDate: Value(next),
          updatedAt: Value(truncateToSecond(now ?? DateTime.now())),
        ),
      );
    });
  }

  Future<void> pause(int id, {DateTime? now}) {
    return db.transaction(() async {
      final row = await _require(id);
      if (row.status != ScheduleStatus.active.name) return;
      await _setStatus(id, ScheduleStatus.paused, now: now);
    });
  }

  /// Resuming does not back-fill occurrences that fell inside the pause: the
  /// schedule continues with the first occurrence on or after today.
  Future<void> resume(int id, {DateTime? now}) {
    return db.transaction(() async {
      final row = await _require(id);
      if (row.status != ScheduleStatus.paused.name) return;
      final current = now ?? DateTime.now();
      final today = dateOnly(current);
      final next = row.nextGenerationDate.isBefore(today)
          ? firstOccurrenceOnOrAfter(row.startDate, Frequency.parse(row.frequency), today)
          : row.nextGenerationDate;
      await (db.update(db.recurringIncomes)..where((r) => r.id.equals(id))).write(
        RecurringIncomesCompanion(
          status: Value(ScheduleStatus.active.name),
          nextGenerationDate: Value(next),
          updatedAt: Value(truncateToSecond(current)),
        ),
      );
    });
  }

  /// Cancelling stops all future generation. Existing transactions stay.
  Future<void> cancel(int id, {DateTime? now}) {
    return db.transaction(() async {
      final row = await _require(id);
      if (row.status == ScheduleStatus.cancelled.name) return;
      await _setStatus(id, ScheduleStatus.cancelled, now: now);
    });
  }

  /// Generates every due occurrence of every active schedule. Safe to call at
  /// any time and any number of times. Returns how many transactions were created.
  Future<int> processDue({DateTime? now}) {
    final current = now ?? DateTime.now();
    return db.transaction(() async {
      var generated = 0;
      final schedules = await (db.select(db.recurringIncomes)
            ..where((r) => r.status.equals(ScheduleStatus.active.name)))
          .get();

      for (final r in schedules) {
        final freq = Frequency.parse(r.frequency);
        final end = r.endDate == null ? null : dateOnly(r.endDate!);
        var next = r.nextGenerationDate;
        var last = r.lastProcessedDate;
        var changed = false;
        var guard = 0;

        while (!next.isAfter(current) &&
            (end == null || !dateOnly(next).isAfter(end)) &&
            guard < maxPerRun) {
          guard++;
          final existing = await (db.select(db.transactions)
                ..where((t) => t.recurringId.equals(r.id) & t.occurrenceDate.equals(next))
                ..limit(1))
              .get();
          if (existing.isEmpty) {
            await transactions.create(
              TransactionInput(
                type: TxType.income,
                amount: r.amount,
                categoryId: r.categoryId,
                subcategoryId: r.subcategoryId,
                date: next,
                notes: r.notes,
              ),
              now: current,
              recurringId: r.id,
              occurrenceDate: next,
            );
            generated++;
          }
          last = next;
          next = firstOccurrenceAfter(r.startDate, freq, next);
          changed = true;
        }

        if (changed) {
          await (db.update(db.recurringIncomes)..where((x) => x.id.equals(r.id))).write(
            RecurringIncomesCompanion(
              nextGenerationDate: Value(next),
              lastProcessedDate: Value(last),
              updatedAt: Value(truncateToSecond(current)),
            ),
          );
        }
      }
      return generated;
    });
  }

  // ---- Helpers -----------------------------------------------------------

  Future<RecurringRow> _require(int id) async {
    final row = await getById(id);
    if (row == null) throw const BudgetException('scheduleNotFound');
    return row;
  }

  Future<void> _setStatus(int id, ScheduleStatus s, {DateTime? now}) async {
    await (db.update(db.recurringIncomes)..where((r) => r.id.equals(id))).write(
      RecurringIncomesCompanion(
        status: Value(s.name),
        updatedAt: Value(truncateToSecond(now ?? DateTime.now())),
      ),
    );
  }

  String? _clean(String? n) {
    final t = n?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  Future<void> _validate(RecurringInput i) async {
    if (i.amount <= 0 || i.amount > kMaxAmount) throw const BudgetException('amountInvalid');
    final cat =
        await (db.select(db.categories)..where((c) => c.id.equals(i.categoryId))).getSingleOrNull();
    if (cat == null) throw const BudgetException('categoryRequired');
    if (cat.type != TxType.income.name) throw const BudgetException('categoryTypeMismatch');
    final sid = i.subcategoryId;
    if (sid != null) {
      final sub =
          await (db.select(db.subcategories)..where((s) => s.id.equals(sid))).getSingleOrNull();
      if (sub == null || sub.categoryId != cat.id) throw const BudgetException('subcategoryMismatch');
    }
    final end = i.endDate;
    if (end != null && dateOnly(end).isBefore(dateOnly(i.startDate))) {
      throw const BudgetException('scheduleInvalidDates');
    }
  }
}
