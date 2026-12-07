import 'package:drift/drift.dart';

import 'seed_data.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Categories,
    Subcategories,
    RecurringIncomes,
    Transactions,
    TransactionHistory,
    SettingsEntries,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e, {this.seedDefaults = true});

  /// When false (used by tests) the default categories are not inserted.
  final bool seedDefaults;

  /// Increase this and add a step in [onUpgrade] for every schema change.
  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          if (seedDefaults) {
            await seedDefaultCategories(this);
          }
        },
        onUpgrade: (m, from, to) async {
          // Future migrations go here, one block per version, e.g.:
          // if (from < 2) { await m.addColumn(transactions, transactions.someColumn); }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
