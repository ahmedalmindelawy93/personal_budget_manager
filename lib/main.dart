import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'data/database/connection.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/transaction_repository.dart';
import 'data/services/recurring_service.dart';
import 'providers/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();

  final db = await openAppDatabase();
  final deviceLanguage = ui.PlatformDispatcher.instance.locale.languageCode;
  final prefs = await SettingsRepository(db).load(
    defaultLanguage: deviceLanguage == 'en' ? 'en' : 'ar',
  );

  // Generate any recurring income that is due (also covers long absences).
  try {
    await RecurringService(db, TransactionRepository(db)).processDue();
  } catch (e, st) {
    debugPrint('Recurring generation failed: $e\n$st');
  }

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialPrefsProvider.overrideWithValue(prefs),
      ],
      child: const BudgetApp(),
    ),
  );
}
