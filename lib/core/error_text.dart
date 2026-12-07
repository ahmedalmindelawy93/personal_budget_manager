import '../l10n/app_localizations.dart';
import 'exceptions.dart';

/// Maps a thrown error to a localized, user-facing message.
String errorText(AppLocalizations l, Object error) {
  if (error is BudgetException) {
    switch (error.code) {
      case 'amountInvalid':
        return l.errAmountInvalid;
      case 'categoryRequired':
        return l.errCategoryRequired;
      case 'categoryTypeMismatch':
        return l.errCategoryTypeMismatch;
      case 'subcategoryMismatch':
        return l.errSubcategoryMismatch;
      case 'transactionNotFound':
        return l.errTransactionNotFound;
      case 'alreadyInTrash':
        return l.errAlreadyInTrash;
      case 'notInTrash':
        return l.errNotInTrash;
      case 'categoryInUse':
        return l.errCategoryInUse;
      case 'subcategoryInUse':
        return l.errSubcategoryInUse;
      case 'nameRequired':
        return l.errNameRequired;
      case 'scheduleNotFound':
        return l.errScheduleNotFound;
      case 'scheduleCancelled':
        return l.errScheduleCancelled;
      case 'scheduleInvalidDates':
        return l.errScheduleInvalidDates;
      case 'backupInvalidFile':
        return l.errBackupInvalidFile;
      case 'backupUnsupportedVersion':
        return l.errBackupUnsupportedVersion;
      case 'backupChecksum':
        return l.errBackupChecksum;
      case 'backupInvalidData':
        return l.errBackupInvalidData;
    }
  }
  return l.errUnexpected;
}
