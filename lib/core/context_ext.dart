import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

extension BuildContextX on BuildContext {
  AppLocalizations get l => AppLocalizations.of(this);
  String get lang => Localizations.localeOf(this).languageCode;
  bool get isAr => lang == 'ar';
  ColorScheme get cs => Theme.of(this).colorScheme;
  TextTheme get tt => Theme.of(this).textTheme;
  FinanceColors get fin => Theme.of(this).extension<FinanceColors>()!;
}
