import 'package:drift/drift.dart';

@DataClassName('CategoryRow')
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nameAr => text().withLength(min: 1, max: 80)();
  TextColumn get nameEn => text().withLength(min: 1, max: 80)();

  /// 'income' | 'expense'
  TextColumn get type => text().check(type.isIn(['income', 'expense']))();
  TextColumn get icon => text()();
  IntColumn get color => integer()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('SubcategoryRow')
class Subcategories extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get categoryId => integer().references(Categories, #id)();
  TextColumn get nameAr => text().withLength(min: 1, max: 80)();
  TextColumn get nameEn => text().withLength(min: 1, max: 80)();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

@DataClassName('RecurringRow')
class RecurringIncomes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get amount => integer().check(amount.isBiggerThanValue(0))();
  IntColumn get categoryId => integer().references(Categories, #id)();
  IntColumn get subcategoryId => integer().nullable().references(Subcategories, #id)();
  TextColumn get notes => text().nullable()();

  /// 'daily' | 'weekly' | 'monthly' | 'yearly'
  TextColumn get frequency => text()();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime().nullable()();

  /// The next occurrence that has not been generated yet.
  DateTimeColumn get nextGenerationDate => dateTime()();

  /// The last occurrence that was processed (generated or already present).
  DateTimeColumn get lastProcessedDate => dateTime().nullable()();

  /// 'active' | 'paused' | 'cancelled'
  TextColumn get status => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

@DataClassName('TransactionRow')
@TableIndex(name: 'idx_transactions_date', columns: {#transactionDate})
@TableIndex(name: 'idx_transactions_category', columns: {#categoryId})
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// 'income' | 'expense'
  TextColumn get type => text().check(type.isIn(['income', 'expense']))();

  /// Whole Iraqi dinars (integer storage, no floating point).
  IntColumn get amount => integer().check(amount.isBiggerThanValue(0))();
  IntColumn get categoryId => integer().references(Categories, #id)();
  IntColumn get subcategoryId => integer().nullable().references(Subcategories, #id)();
  DateTimeColumn get transactionDate => dateTime()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  /// Soft-delete flag: true = the transaction is in the Trash.
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  /// Set when generated from a recurring income schedule.
  IntColumn get recurringId => integer().nullable().references(RecurringIncomes, #id)();
  DateTimeColumn get occurrenceDate => dateTime().nullable()();

  /// A schedule can never produce the same occurrence twice.
  @override
  List<Set<Column>> get uniqueKeys => [
        {recurringId, occurrenceDate},
      ];
}

/// Audit trail. Deliberately has no foreign key to Transactions so that the
/// history survives even when a transaction is permanently deleted.
@DataClassName('HistoryRow')
@TableIndex(name: 'idx_history_transaction', columns: {#transactionId})
class TransactionHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get transactionId => integer()();

  /// created | updated | deleted | restored | permanentlyDeleted | generated
  TextColumn get action => text()();
  TextColumn get oldValues => text().nullable()();
  TextColumn get newValues => text().nullable()();
  TextColumn get details => text().nullable()();
  DateTimeColumn get timestamp => dateTime()();
}

@DataClassName('SettingRow')
class SettingsEntries extends Table {
  TextColumn get settingKey => text()();
  TextColumn get settingValue => text()();

  @override
  Set<Column> get primaryKey => {settingKey};
}
