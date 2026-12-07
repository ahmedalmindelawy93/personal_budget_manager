import 'package:flutter/material.dart' show ThemeMode;

import '../database/app_database.dart';

class AppPrefs {
  const AppPrefs({required this.languageCode, required this.themeMode});

  final String languageCode; // 'ar' | 'en'
  final ThemeMode themeMode;

  AppPrefs copyWith({String? languageCode, ThemeMode? themeMode}) => AppPrefs(
        languageCode: languageCode ?? this.languageCode,
        themeMode: themeMode ?? this.themeMode,
      );
}

/// User preferences, persisted in the database (so they are part of backups).
class SettingsRepository {
  SettingsRepository(this.db);

  final AppDatabase db;

  static const keyLanguage = 'language';
  static const keyTheme = 'themeMode';

  static String themeToString(ThemeMode m) => switch (m) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };

  static ThemeMode themeFromString(String? s) => switch (s) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  Future<AppPrefs> load({String defaultLanguage = 'ar'}) async {
    final rows = await db.select(db.settingsEntries).get();
    final map = {for (final r in rows) r.settingKey: r.settingValue};
    final lang = map[keyLanguage];
    return AppPrefs(
      languageCode: (lang == 'ar' || lang == 'en') ? lang! : defaultLanguage,
      themeMode: themeFromString(map[keyTheme]),
    );
  }

  Future<void> _put(String key, String value) async {
    await db.into(db.settingsEntries).insertOnConflictUpdate(
          SettingsEntriesCompanion.insert(settingKey: key, settingValue: value),
        );
  }

  Future<void> setLanguage(String code) => _put(keyLanguage, code);

  Future<void> setThemeMode(ThemeMode mode) => _put(keyTheme, themeToString(mode));
}
