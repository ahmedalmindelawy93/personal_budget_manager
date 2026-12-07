import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_budget_manager/core/enums.dart';
import 'package:personal_budget_manager/core/exceptions.dart';
import 'package:personal_budget_manager/data/repositories/settings_repository.dart';
import 'package:personal_budget_manager/data/repositories/transaction_repository.dart';
import 'package:personal_budget_manager/data/services/backup_service.dart';
import 'package:personal_budget_manager/data/services/recurring_service.dart';

import 'helpers.dart';

Matcher backupError(String code) => throwsA(isA<BudgetException>().having((e) => e.code, 'code', code));

/// Rebuilds a backup with a modified `data` section and a VALID checksum, so
/// the structural integrity checks (not the checksum) are what must catch it.
String rewrite(String json, void Function(Map<String, dynamic> data) change) {
  final env = jsonDecode(json) as Map<String, dynamic>;
  final data = env['data'] as Map<String, dynamic>;
  change(data);
  env['checksum'] = sha256.convert(utf8.encode(jsonEncode(data))).toString();
  return jsonEncode(env);
}

void main() {
  late TestEnv a;
  late int deletedId;
  setUp(() async {
    a = await TestEnv.create();
    await a.income(2000000, DateTime(2026, 1, 1, 9));
    final keep = await a.expense(75000, DateTime(2026, 1, 2, 10), sub: a.groceries, notes: 'ملاحظة عربية');
    deletedId = await a.expense(5000, DateTime(2026, 1, 3));
    await a.tx.moveToTrash(deletedId);
    await a.tx.update(
      keep,
      TransactionInput(
        type: TxType.expense,
        amount: 80000,
        categoryId: a.food,
        subcategoryId: a.groceries,
        date: DateTime(2026, 1, 2, 10),
        notes: 'ملاحظة عربية',
      ),
    );
    await a.recurring.create(RecurringInput(
      amount: 300000,
      categoryId: a.salary,
      frequency: Frequency.monthly,
      startDate: DateTime(2026, 2, 1),
    ));
    await a.recurring.processDue(now: DateTime(2026, 3, 5));
    final settings = SettingsRepository(a.db);
    await settings.setLanguage('en');
    await settings.setThemeMode(ThemeMode.dark);
  });
  tearDown(() => a.close());

  test('export contains everything and validates', () async {
    final json = await BackupService(a.db).exportJson(now: DateTime.utc(2026, 4, 1));
    final p = BackupService(a.db).validate(json);
    expect(p.categories.length, 4);
    expect(p.subcategories.length, 1);
    expect(p.transactions.length, 5); // 3 manual (1 in Trash) + 2 generated
    expect(p.activeTransactionCount, 4);
    expect(p.trashCount, 1);
    expect(p.recurring.length, 1);
    expect(p.history.isNotEmpty, isTrue);
    expect(p.settings, {'language': 'en', 'themeMode': 'dark'});
    expect(p.createdAt, isNotNull);
    expect(json.contains('ملاحظة عربية'), isTrue);
  });

  test('restore into an empty device reproduces the data exactly', () async {
    final json = await BackupService(a.db).exportJson();
    final b = await TestEnv.create();
    final service = BackupService(b.db);
    await service.restore(service.validate(json));

    Future<List<Object?>> snapshot(TestEnv e) async => [
          for (final r in await e.db.select(e.db.categories).get()) r.toJson(),
          for (final r in await e.db.select(e.db.subcategories).get()) r.toJson(),
          for (final r in await e.db.select(e.db.transactions).get()) r.toJson(),
          for (final r in await e.db.select(e.db.transactionHistory).get()) r.toJson(),
          for (final r in await e.db.select(e.db.recurringIncomes).get()) r.toJson(),
          for (final r in await e.db.select(e.db.settingsEntries).get()) r.toJson(),
        ];
    expect(await snapshot(b), await snapshot(a));

    // Trash and history survive.
    expect((await b.tx.getById(deletedId))!.isDeleted, isTrue);
    expect((await b.tx.getHistory(deletedId)).map((h) => h.action), ['deleted', 'created']);
    // Settings are restored.
    final prefs = await SettingsRepository(b.db).load();
    expect(prefs.languageCode, 'en');
    expect(prefs.themeMode, ThemeMode.dark);

    // The restored database keeps working (ids continue, schedules do not duplicate).
    final id = await b.expense(1000, DateTime(2026, 5, 1));
    expect(id, greaterThan(5));
    final before = (await b.tx.getActive()).length;
    await b.recurring.processDue(now: DateTime(2026, 3, 5));
    expect((await b.tx.getActive()).length, before);
    await b.close();
  });

  test('restore replaces existing data', () async {
    final json = await BackupService(a.db).exportJson();
    final b = await TestEnv.create();
    await b.income(999, DateTime(2026, 9, 9));
    final service = BackupService(b.db);
    await service.restore(service.validate(json));
    final rows = await b.db.select(b.db.transactions).get();
    expect(rows.any((t) => t.amount == 999), isFalse);
    expect(rows.length, 5);
    await b.close();
  });

  test('a failing restore changes nothing (atomic)', () async {
    final json = await BackupService(a.db).exportJson();
    final preview = BackupService(a.db).validate(json);
    final b = await TestEnv.create();
    await b.income(999, DateTime(2026, 9, 9));
    // Sabotage: transactions that reference categories which are not restored.
    final broken = BackupPreview(
      createdAt: preview.createdAt,
      categories: const [],
      subcategories: const [],
      transactions: preview.transactions,
      history: preview.history,
      recurring: const [],
      settings: preview.settings,
    );
    await expectLater(BackupService(b.db).restore(broken), throwsA(anything));
    final rows = await b.db.select(b.db.transactions).get();
    expect(rows.length, 1);
    expect(rows.single.amount, 999);
    expect((await b.cats.getCategories()).length, 4);
    await b.close();
  });

  group('invalid backups are rejected before anything is touched', () {
    late String json;
    late BackupService service;
    setUp(() async {
      service = BackupService(a.db);
      json = await service.exportJson();
    });

    test('not JSON / empty / wrong shape', () {
      expect(() => service.validate(''), backupError('backupInvalidFile'));
      expect(() => service.validate('not json at all'), backupError('backupInvalidFile'));
      expect(() => service.validate('[1,2,3]'), backupError('backupInvalidFile'));
      expect(() => service.validate('{"hello":"world"}'), backupError('backupInvalidFile'));
      expect(() => service.validate(json.substring(0, json.length ~/ 2)), backupError('backupInvalidFile'));
    });

    test('unsupported version', () {
      final env = jsonDecode(json) as Map<String, dynamic>;
      env['version'] = 99;
      expect(() => service.validate(jsonEncode(env)), backupError('backupUnsupportedVersion'));
    });

    test('tampered content fails the checksum', () {
      final tampered = json.replaceFirst('"amount":2000000', '"amount":9000000');
      expect(tampered, isNot(json));
      expect(() => service.validate(tampered), backupError('backupChecksum'));
    });

    test('missing sections', () {
      final env = jsonDecode(json) as Map<String, dynamic>;
      (env['data'] as Map<String, dynamic>).remove('transactions');
      expect(() => service.validate(jsonEncode(env)), backupError('backupChecksum'));
      final fixed = rewrite(json, (d) => d.remove('transactions'));
      expect(() => service.validate(fixed), backupError('backupInvalidData'));
    });

    test('references to missing categories', () {
      final bad = rewrite(json, (d) => (d['categories'] as List).removeAt(0));
      expect(() => service.validate(bad), backupError('backupInvalidData'));
    });

    test('zero amounts', () {
      final bad = rewrite(json, (d) => ((d['transactions'] as List).first as Map)['amount'] = 0);
      expect(() => service.validate(bad), backupError('backupInvalidData'));
    });

    test('type that does not match the category', () {
      final bad = rewrite(json, (d) => ((d['transactions'] as List).first as Map)['type'] = 'expense');
      expect(() => service.validate(bad), backupError('backupInvalidData'));
    });

    test('duplicate ids', () {
      final bad = rewrite(json, (d) {
        final t = d['transactions'] as List;
        (t[1] as Map)['id'] = (t[0] as Map)['id'];
      });
      expect(() => service.validate(bad), backupError('backupInvalidData'));
    });

    test('invalid settings values', () {
      final bad = rewrite(json, (d) => (d['settings'] as Map)['language'] = 'fr');
      expect(() => service.validate(bad), backupError('backupInvalidData'));
    });

    test('a valid but unmodified backup passes', () {
      expect(() => service.validate(json), returnsNormally);
      final same = rewrite(json, (d) {});
      expect(() => service.validate(same), returnsNormally);
    });
  });
}
