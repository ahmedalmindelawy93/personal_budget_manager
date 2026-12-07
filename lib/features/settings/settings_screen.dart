import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/context_ext.dart';
import '../../core/error_text.dart';
import '../../core/format.dart';
import '../../data/services/backup_service.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';
import '../categories/categories_screen.dart';
import '../recurring/recurring_screen.dart';
import '../trash/trash_screen.dart';

enum _RestoreChoice { cancel, backupFirst, replace }

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<bool> _export(BuildContext context, WidgetRef ref) async {
    final l = context.l;
    try {
      final json = await ref.read(backupServiceProvider).exportJson();
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final name = 'budget_backup_${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}.json';
      final path = await FilePicker.platform.saveFile(
        dialogTitle: l.backupDialogTitle,
        fileName: name,
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: Uint8List.fromList(utf8.encode(json)),
      );
      if (!context.mounted) return false;
      if (path == null) {
        showSnack(context, l.backupCancelled);
        return false;
      }
      showSnack(context, l.backupSaved);
      return true;
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(l, e));
      return false;
    }
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final l = context.l;
    final service = ref.read(backupServiceProvider);
    final f = Fmt.of(context);
    try {
      final picked = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) throw const FormatException('no data');

      // Validate integrity BEFORE touching any existing data.
      final BackupPreview preview;
      try {
        preview = service.validate(utf8.decode(bytes));
      } on FormatException {
        if (context.mounted) await _showError(context, l.errBackupInvalidFile);
        return;
      }
      if (!context.mounted) return;

      final current = ref.read(overallTotalsProvider).count;
      while (true) {
        final choice = await showDialog<_RestoreChoice>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            icon: Icon(Icons.warning_amber_rounded, color: ctx.fin.expense, size: 36),
            title: Text(l.restoreConfirmTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.restoreWarning(current)),
                  const SizedBox(height: 12),
                  Text(l.backupContains, style: ctx.tt.titleSmall),
                  const SizedBox(height: 4),
                  if (preview.createdAt != null) Text(l.backupDate(f.dateTime(preview.createdAt!))),
                  Text(l.backupTransactions(preview.activeTransactionCount)),
                  Text(l.backupTrash(preview.trashCount)),
                  Text(l.backupCategories(preview.categories.length)),
                  Text(l.backupSchedules(preview.recurring.length)),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, _RestoreChoice.cancel),
                child: Text(l.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, _RestoreChoice.backupFirst),
                child: Text(l.backupCurrentFirst),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: ctx.fin.expenseStrong,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(64, 44),
                ),
                onPressed: () => Navigator.pop(ctx, _RestoreChoice.replace),
                child: Text(l.replaceData),
              ),
            ],
          ),
        );
        if (!context.mounted) return;
        if (choice == _RestoreChoice.backupFirst) {
          await _export(context, ref);
          if (!context.mounted) return;
          continue;
        }
        if (choice != _RestoreChoice.replace) return;
        break;
      }

      await service.restore(preview);
      await ref.read(settingsProvider.notifier).reload();
      if (context.mounted) await _showInfo(context, l.restoreDone);
    } catch (e) {
      if (context.mounted) await _showError(context, errorText(l, e));
    }
  }

  Future<void> _showError(BuildContext context, String message) {
    final l = context.l;
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.error_outline, color: ctx.fin.expense),
        title: Text(l.restoreFailed),
        content: Text('$message\n\n${l.dataUnchanged}'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.ok))],
      ),
    );
  }

  Future<void> _showInfo(BuildContext context, String message) {
    final l = context.l;
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.check_circle_outline, color: ctx.fin.income),
        content: Text(message),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.ok))],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final prefs = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final trashCount = ref.watch(trashProvider).valueOrNull?.length ?? 0;

    Widget section(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Text(
            title,
            style: context.tt.labelLarge?.copyWith(color: context.cs.primary, fontWeight: FontWeight.w700),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          section(l.appearance),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.language, style: context.tt.titleSmall),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      segments: [
                        ButtonSegment(value: 'ar', label: Text(l.languageArabic)),
                        ButtonSegment(value: 'en', label: Text(l.languageEnglish)),
                      ],
                      selected: {prefs.languageCode},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) => notifier.setLanguage(s.first),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(l.theme, style: context.tt.titleSmall),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: [
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text(l.themeLight),
                          icon: const Icon(Icons.light_mode_outlined),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text(l.themeDark),
                          icon: const Icon(Icons.dark_mode_outlined),
                        ),
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text(l.themeSystem),
                          icon: const Icon(Icons.brightness_auto_outlined),
                        ),
                      ],
                      selected: {prefs.themeMode},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) => notifier.setThemeMode(s.first),
                    ),
                  ),
                ],
              ),
            ),
          ),
          section(l.manage),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: Text(l.categories),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CategoriesScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.autorenew_rounded),
            title: Text(l.recurringIncome),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecurringScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded),
            title: Text(l.trash),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (trashCount > 0) Badge(label: Text('$trashCount')),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TrashScreen())),
          ),
          section(l.data),
          ListTile(
            leading: const Icon(Icons.upload_file_rounded),
            title: Text(l.backup),
            subtitle: Text(l.backupSubtitle),
            onTap: () => _export(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.download_rounded),
            title: Text(l.restore),
            subtitle: Text(l.restoreSubtitle),
            onTap: () => _restore(context, ref),
          ),
          section(l.about),
          ListTile(
            leading: const Icon(Icons.info_outline_rounded),
            title: Text(l.aboutApp),
            subtitle: Text(l.aboutSubtitle),
            onTap: () => showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(l.appTitle),
                content: Text('${l.aboutDescription}\n\n${l.version}: $kAppVersion'),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.ok))],
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.tag_rounded),
            title: Text(l.version),
            trailing: Text(kAppVersion, textDirection: TextDirection.ltr),
          ),
        ],
      ),
    );
  }
}
