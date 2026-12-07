import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/dates.dart';
import '../core/stats.dart';
import '../data/database/app_database.dart';
import '../data/repositories/category_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/transaction_repository.dart';
import '../data/services/backup_service.dart';
import '../data/services/recurring_service.dart';
import '../models/tx_view.dart';

// ---- Infrastructure (overridden in main.dart) ----------------------------

final databaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('databaseProvider must be overridden');
});

final initialPrefsProvider = Provider<AppPrefs>((ref) {
  throw UnimplementedError('initialPrefsProvider must be overridden');
});

final settingsRepoProvider = Provider((ref) => SettingsRepository(ref.watch(databaseProvider)));
final transactionRepoProvider = Provider((ref) => TransactionRepository(ref.watch(databaseProvider)));
final categoryRepoProvider = Provider((ref) => CategoryRepository(ref.watch(databaseProvider)));
final recurringServiceProvider = Provider(
  (ref) => RecurringService(ref.watch(databaseProvider), ref.watch(transactionRepoProvider)),
);
final backupServiceProvider = Provider((ref) => BackupService(ref.watch(databaseProvider)));

// ---- Settings -------------------------------------------------------------

class SettingsNotifier extends Notifier<AppPrefs> {
  @override
  AppPrefs build() => ref.read(initialPrefsProvider);

  Future<void> setLanguage(String code) async {
    state = state.copyWith(languageCode: code);
    await ref.read(settingsRepoProvider).setLanguage(code);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await ref.read(settingsRepoProvider).setThemeMode(mode);
  }

  /// Re-reads preferences from the database (after a backup restore).
  Future<void> reload() async {
    state = await ref.read(settingsRepoProvider).load(defaultLanguage: state.languageCode);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppPrefs>(SettingsNotifier.new);

// ---- UI state --------------------------------------------------------------

final shellIndexProvider = StateProvider<int>((ref) => 0);

/// "Now" for month-based summaries; refreshed when the app is resumed.
final nowProvider = StateProvider<DateTime>((ref) => DateTime.now());

// ---- Data streams -----------------------------------------------------------

final categoriesProvider = StreamProvider<List<CategoryRow>>(
  (ref) => ref.watch(categoryRepoProvider).watchCategories(),
);

final subcategoriesProvider = StreamProvider<List<SubcategoryRow>>(
  (ref) => ref.watch(categoryRepoProvider).watchSubcategories(),
);

final transactionsProvider = StreamProvider<List<TransactionRow>>(
  (ref) => ref.watch(transactionRepoProvider).watchActive(),
);

final trashProvider = StreamProvider<List<TransactionRow>>(
  (ref) => ref.watch(transactionRepoProvider).watchTrash(),
);

final recurringProvider = StreamProvider<List<RecurringRow>>(
  (ref) => ref.watch(recurringServiceProvider).watchAll(),
);

final transactionByIdProvider = StreamProvider.family<TransactionRow?, int>(
  (ref, id) => ref.watch(transactionRepoProvider).watchById(id),
);

final historyProvider = StreamProvider.family<List<HistoryRow>, int>(
  (ref, id) => ref.watch(transactionRepoProvider).watchHistory(id),
);

// ---- Derived data ------------------------------------------------------------

final categoryMapProvider = Provider<Map<int, CategoryRow>>((ref) {
  final list = ref.watch(categoriesProvider).valueOrNull ?? const <CategoryRow>[];
  return {for (final c in list) c.id: c};
});

final subcategoryMapProvider = Provider<Map<int, SubcategoryRow>>((ref) {
  final list = ref.watch(subcategoriesProvider).valueOrNull ?? const <SubcategoryRow>[];
  return {for (final s in list) s.id: s};
});

final txViewsProvider = Provider<List<TxView>>((ref) {
  final txs = ref.watch(transactionsProvider).valueOrNull ?? const <TransactionRow>[];
  return buildViews(txs, ref.watch(categoryMapProvider), ref.watch(subcategoryMapProvider));
});

final trashViewsProvider = Provider<List<TxView>>((ref) {
  final txs = ref.watch(trashProvider).valueOrNull ?? const <TransactionRow>[];
  return buildViews(txs, ref.watch(categoryMapProvider), ref.watch(subcategoryMapProvider));
});

/// All-time balance: total income - total expenses (Trash excluded).
final overallTotalsProvider = Provider<Totals>((ref) {
  return computeTotals(ref.watch(transactionsProvider).valueOrNull ?? const <TransactionRow>[]);
});

final monthTotalsProvider = Provider<Totals>((ref) {
  final txs = ref.watch(transactionsProvider).valueOrNull ?? const <TransactionRow>[];
  final span = spanFor(StatsPeriod.month, ref.watch(nowProvider));
  return computeTotals(inSpan(txs, span));
});
