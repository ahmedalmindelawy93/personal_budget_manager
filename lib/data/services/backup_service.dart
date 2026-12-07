import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../../core/constants.dart';
import '../../core/enums.dart';
import '../../core/exceptions.dart';
import '../database/app_database.dart';
import '../repositories/settings_repository.dart';

/// A fully parsed and validated backup, ready to be restored.
class BackupPreview {
  BackupPreview({
    required this.createdAt,
    required this.categories,
    required this.subcategories,
    required this.transactions,
    required this.history,
    required this.recurring,
    required this.settings,
  });

  final DateTime? createdAt;
  final List<CategoryRow> categories;
  final List<SubcategoryRow> subcategories;
  final List<TransactionRow> transactions;
  final List<HistoryRow> history;
  final List<RecurringRow> recurring;
  final Map<String, String> settings;

  int get activeTransactionCount => transactions.where((t) => !t.isDeleted).length;
  int get trashCount => transactions.where((t) => t.isDeleted).length;
}

/// Exports the whole database to a portable JSON document and restores it.
///
/// Format: { format, version, appVersion, createdAt, counts, checksum, data }
/// where `checksum` is the SHA-256 of the canonical JSON encoding of `data`.
class BackupService {
  BackupService(this.db);

  final AppDatabase db;

  Future<String> exportJson({DateTime? now}) async {
    final categories = await db.select(db.categories).get();
    final subcategories = await db.select(db.subcategories).get();
    final transactions = await db.select(db.transactions).get();
    final history = await db.select(db.transactionHistory).get();
    final recurring = await db.select(db.recurringIncomes).get();
    final settingRows = await db.select(db.settingsEntries).get();

    final data = <String, Object?>{
      'categories': [for (final r in categories) r.toJson()],
      'subcategories': [for (final r in subcategories) r.toJson()],
      'transactions': [for (final r in transactions) r.toJson()],
      'history': [for (final r in history) r.toJson()],
      'recurring': [for (final r in recurring) r.toJson()],
      'settings': {for (final s in settingRows) s.settingKey: s.settingValue},
    };

    final envelope = <String, Object?>{
      'format': kBackupFormatId,
      'version': kBackupFormatVersion,
      'appVersion': kAppVersion,
      'createdAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
      'counts': {
        'categories': categories.length,
        'subcategories': subcategories.length,
        'transactions': transactions.length,
        'history': history.length,
        'recurring': recurring.length,
      },
      'checksum': _checksum(data),
      'data': data,
    };
    return jsonEncode(envelope);
  }

  /// Parses and fully validates a backup. Throws [BudgetException] with a
  /// `backup*` code if the file is not a valid, intact backup. Never touches
  /// the database.
  BackupPreview validate(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } catch (_) {
      throw const BudgetException('backupInvalidFile');
    }
    if (decoded is! Map || decoded['format'] != kBackupFormatId) {
      throw const BudgetException('backupInvalidFile');
    }
    final version = decoded['version'];
    if (version is! int || version < 1 || version > kBackupFormatVersion) {
      throw const BudgetException('backupUnsupportedVersion');
    }
    final data = decoded['data'];
    if (data is! Map) throw const BudgetException('backupInvalidData');
    if (decoded['checksum'] != _checksum(data)) {
      throw const BudgetException('backupChecksum');
    }

    final categories = _rows(data['categories'], CategoryRow.fromJson);
    final subcategories = _rows(data['subcategories'], SubcategoryRow.fromJson);
    final transactions = _rows(data['transactions'], TransactionRow.fromJson);
    final history = _rows(data['history'], HistoryRow.fromJson);
    final recurring = _rows(data['recurring'], RecurringRow.fromJson);

    final settings = <String, String>{};
    final rawSettings = data['settings'];
    if (rawSettings is! Map) throw const BudgetException('backupInvalidData');
    rawSettings.forEach((k, v) {
      if (k is! String || v is! String) throw const BudgetException('backupInvalidData');
      settings[k] = v;
    });

    _checkIntegrity(categories, subcategories, transactions, history, recurring, settings);

    final counts = decoded['counts'];
    if (counts is Map) {
      final ok = counts['categories'] == categories.length &&
          counts['subcategories'] == subcategories.length &&
          counts['transactions'] == transactions.length &&
          counts['history'] == history.length &&
          counts['recurring'] == recurring.length;
      if (!ok) throw const BudgetException('backupInvalidData');
    }

    DateTime? createdAt;
    final rawDate = decoded['createdAt'];
    if (rawDate is String) createdAt = DateTime.tryParse(rawDate)?.toLocal();

    return BackupPreview(
      createdAt: createdAt,
      categories: categories,
      subcategories: subcategories,
      transactions: transactions,
      history: history,
      recurring: recurring,
      settings: settings,
    );
  }

  /// Replaces ALL current data with the backup, atomically: if anything fails
  /// the database is left exactly as it was.
  Future<void> restore(BackupPreview p) {
    return db.transaction(() async {
      await db.delete(db.transactionHistory).go();
      await db.delete(db.transactions).go();
      await db.delete(db.recurringIncomes).go();
      await db.delete(db.subcategories).go();
      await db.delete(db.categories).go();
      await db.delete(db.settingsEntries).go();

      await db.batch((b) {
        b.insertAll(db.categories, p.categories);
        b.insertAll(db.subcategories, p.subcategories);
        b.insertAll(db.recurringIncomes, p.recurring);
        b.insertAll(db.transactions, p.transactions);
        b.insertAll(db.transactionHistory, p.history);
        b.insertAll(db.settingsEntries, [
          for (final e in p.settings.entries)
            SettingsEntriesCompanion.insert(settingKey: e.key, settingValue: e.value),
        ]);
      });
    });
  }

  // ---- Internals ---------------------------------------------------------

  String _checksum(Object? data) => sha256.convert(utf8.encode(jsonEncode(data))).toString();

  List<T> _rows<T>(Object? raw, T Function(Map<String, dynamic>) fromJson) {
    if (raw is! List) throw const BudgetException('backupInvalidData');
    try {
      return [
        for (final e in raw) fromJson(Map<String, dynamic>.from(e as Map)),
      ];
    } catch (_) {
      throw const BudgetException('backupInvalidData');
    }
  }

  void _checkIntegrity(
    List<CategoryRow> categories,
    List<SubcategoryRow> subcategories,
    List<TransactionRow> transactions,
    List<HistoryRow> history,
    List<RecurringRow> recurring,
    Map<String, String> settings,
  ) {
    Never fail() => throw const BudgetException('backupInvalidData');

    bool uniqueIds(Iterable<int> ids) => ids.toSet().length == ids.length;
    if (!uniqueIds(categories.map((e) => e.id)) ||
        !uniqueIds(subcategories.map((e) => e.id)) ||
        !uniqueIds(transactions.map((e) => e.id)) ||
        !uniqueIds(history.map((e) => e.id)) ||
        !uniqueIds(recurring.map((e) => e.id))) {
      fail();
    }

    final catById = {for (final c in categories) c.id: c};
    for (final c in categories) {
      if (c.type != TxType.income.name && c.type != TxType.expense.name) fail();
      if (c.nameAr.trim().isEmpty || c.nameEn.trim().isEmpty) fail();
    }

    final subById = {for (final s in subcategories) s.id: s};
    for (final s in subcategories) {
      if (!catById.containsKey(s.categoryId)) fail();
    }

    final recurringIds = {for (final r in recurring) r.id};
    for (final r in recurring) {
      final cat = catById[r.categoryId];
      if (cat == null || r.amount <= 0) fail();
      final sid = r.subcategoryId;
      if (sid != null && subById[sid]?.categoryId != r.categoryId) fail();
      try {
        Frequency.parse(r.frequency);
        ScheduleStatus.parse(r.status);
      } catch (_) {
        fail();
      }
    }

    final seenOccurrences = <String>{};
    for (final t in transactions) {
      final cat = catById[t.categoryId];
      if (cat == null || t.amount <= 0 || t.amount > kMaxAmount) fail();
      if (t.type != cat.type) fail();
      final sid = t.subcategoryId;
      if (sid != null && subById[sid]?.categoryId != t.categoryId) fail();
      if (t.isDeleted && t.deletedAt == null) fail();
      final rid = t.recurringId;
      if (rid != null) {
        if (!recurringIds.contains(rid) || t.occurrenceDate == null) fail();
        if (!seenOccurrences.add('$rid|${t.occurrenceDate!.millisecondsSinceEpoch}')) fail();
      }
    }

    for (final h in history) {
      try {
        HistoryAction.parse(h.action);
      } catch (_) {
        fail();
      }
    }

    for (final e in settings.entries) {
      if (e.key == SettingsRepository.keyLanguage && e.value != 'ar' && e.value != 'en') fail();
      if (e.key == SettingsRepository.keyTheme &&
          e.value != 'light' &&
          e.value != 'dark' &&
          e.value != 'system') {
        fail();
      }
    }
  }
}
