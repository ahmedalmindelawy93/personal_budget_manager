import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/context_ext.dart';
import '../../core/enums.dart';
import '../../core/error_text.dart';
import '../../core/format.dart';
import '../../data/database/app_database.dart';
import '../../l10n/app_localizations.dart';
import '../../models/tx_view.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';
import 'transaction_form_screen.dart';

/// Details of one transaction (active or in Trash) plus its full audit history.
class TransactionDetailsScreen extends ConsumerWidget {
  const TransactionDetailsScreen({super.key, required this.transactionId});

  final int transactionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final txAsync = ref.watch(transactionByIdProvider(transactionId));
    final history = ref.watch(historyProvider(transactionId)).valueOrNull ?? const <HistoryRow>[];
    final cats = ref.watch(categoryMapProvider);
    final subs = ref.watch(subcategoryMapProvider);

    final tx = txAsync.valueOrNull;
    if (tx == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l.transactionDetails)),
        body: txAsync.isLoading
            ? const Center(child: CircularProgressIndicator())
            : EmptyState(icon: Icons.search_off_rounded, message: l.errTransactionNotFound),
      );
    }

    final category = cats[tx.categoryId];
    final sub = tx.subcategoryId == null ? null : subs[tx.subcategoryId];
    final fin = context.fin;
    final f = Fmt.of(context);
    final color = tx.isIncome ? fin.income : fin.expense;
    final isTrashed = tx.isDeleted;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.transactionDetails),
        actions: [
          if (!isTrashed)
            IconButton(
              tooltip: l.edit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => openTransactionForm(context, editing: tx),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (isTrashed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                color: fin.expenseContainer,
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, color: fin.expense),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tx.deletedAt == null ? l.inTrash : l.deletedOn(f.dateTime(tx.deletedAt!)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          AppCard(
            color: color.withValues(alpha: 0.10),
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                if (category != null) CategoryAvatar(category: category, size: 56),
                const SizedBox(height: 12),
                Text(
                  tx.isIncome ? l.income : l.expense,
                  style: context.tt.labelLarge?.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  child: AmountText(
                    tx.isIncome ? tx.amount : -tx.amount,
                    signed: true,
                    style: context.tt.displaySmall!.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                _InfoRow(
                  icon: Icons.category_outlined,
                  label: l.category,
                  value: category?.nameFor(context.lang) ?? '—',
                ),
                if (sub != null)
                  _InfoRow(
                    icon: Icons.subdirectory_arrow_right_rounded,
                    label: l.subcategory,
                    value: sub.nameFor(context.lang),
                  ),
                _InfoRow(
                  icon: Icons.event_rounded,
                  label: l.dateAndTime,
                  value: f.dateTime(tx.transactionDate),
                ),
                if (tx.notes != null)
                  _InfoRow(icon: Icons.notes_rounded, label: l.notes, value: tx.notes!),
                if (tx.recurringId != null)
                  _InfoRow(
                    icon: Icons.autorenew_rounded,
                    label: l.source,
                    value: l.generatedFromRecurring,
                  ),
                _InfoRow(
                  icon: Icons.add_circle_outline,
                  label: l.createdAt,
                  value: f.dateTime(tx.createdAt),
                ),
                _InfoRow(
                  icon: Icons.update_rounded,
                  label: l.updatedAt,
                  value: f.dateTime(tx.updatedAt),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (isTrashed)
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _restore(context, ref, tx),
                    icon: const Icon(Icons.restore_from_trash_rounded),
                    label: Text(l.restore),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 52),
                      foregroundColor: fin.expense,
                    ),
                    onPressed: () => _deleteForever(context, ref, tx),
                    icon: const Icon(Icons.delete_forever_rounded),
                    label: Text(l.deleteForever),
                  ),
                ),
              ],
            )
          else
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                foregroundColor: fin.expense,
              ),
              onPressed: () => _moveToTrash(context, ref, tx),
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text(l.moveToTrash),
            ),
          const SizedBox(height: 24),
          SectionHeader(title: l.history),
          if (history.isEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(l.noHistory, style: TextStyle(color: context.cs.onSurfaceVariant)),
            )
          else
            for (final h in history) _HistoryTile(entry: h),
        ],
      ),
    );
  }

  Future<void> _moveToTrash(BuildContext context, WidgetRef ref, TransactionRow tx) async {
    final l = context.l;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(transactionRepoProvider);
    try {
      await repo.moveToTrash(tx.id);
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(l.movedToTrash),
          action: SnackBarAction(
            label: l.undo,
            onPressed: () async {
              try {
                await repo.restore(tx.id);
              } catch (_) {}
            },
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(l, e));
    }
  }

  Future<void> _restore(BuildContext context, WidgetRef ref, TransactionRow tx) async {
    final l = context.l;
    try {
      await ref.read(transactionRepoProvider).restore(tx.id);
      if (context.mounted) showSnack(context, l.transactionRestored);
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(l, e));
    }
  }

  Future<void> _deleteForever(BuildContext context, WidgetRef ref, TransactionRow tx) async {
    final l = context.l;
    final ok = await confirmDialog(
      context,
      title: l.deleteForeverTitle,
      message: l.deleteForeverMessage,
      confirmLabel: l.deleteForever,
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(transactionRepoProvider).deletePermanently(tx.id);
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(l.deletedPermanently)));
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(l, e));
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: context.cs.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
                Text(value, style: context.tt.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry});

  final HistoryRow entry;

  static Map<String, dynamic>? _decode(String? raw) {
    if (raw == null) return null;
    try {
      final v = jsonDecode(raw);
      return v is Map ? Map<String, dynamic>.from(v) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final f = Fmt.of(context);
    final fin = context.fin;
    HistoryAction? action;
    try {
      action = HistoryAction.parse(entry.action);
    } catch (_) {}

    final (icon, color, label) = switch (action) {
      HistoryAction.created => (Icons.add_circle_outline, fin.income, l.historyCreated),
      HistoryAction.updated => (Icons.edit_outlined, context.cs.primary, l.historyUpdated),
      HistoryAction.deleted => (Icons.delete_outline, fin.expense, l.historyDeleted),
      HistoryAction.restored => (Icons.restore_from_trash_rounded, fin.income, l.historyRestored),
      HistoryAction.permanentlyDeleted =>
        (Icons.delete_forever_rounded, fin.expense, l.historyPermanentlyDeleted),
      HistoryAction.generated => (Icons.autorenew_rounded, fin.income, l.historyGenerated),
      null => (Icons.help_outline, context.cs.outline, entry.action),
    };

    final lines = describeHistory(
      l,
      f,
      context.lang,
      action,
      _decode(entry.oldValues),
      _decode(entry.newValues),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: context.tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                    f.dateTime(entry.timestamp),
                    style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant),
                  ),
                  if (lines.isNotEmpty) const SizedBox(height: 6),
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(line, style: context.tt.bodyMedium),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Human-readable lines for one audit entry. For updates, only the fields that
/// actually changed are listed ("Amount: 5,000 IQD → 7,500 IQD").
List<String> describeHistory(
  AppLocalizations l,
  Fmt f,
  String lang,
  HistoryAction? action,
  Map<String, dynamic>? oldV,
  Map<String, dynamic>? newV,
) {
  String name(Map<String, dynamic> v, String base) =>
      (lang == 'ar' ? v['${base}NameAr'] : v['${base}NameEn'])?.toString() ?? '—';

  String typeName(Object? t) => t == TxType.income.name ? l.income : l.expense;

  String dateText(Object? iso) {
    final d = DateTime.tryParse(iso?.toString() ?? '');
    return d == null ? '—' : f.dateTime(d);
  }

  String money(Object? a) => a is int ? f.money(a) : '—';

  String notesText(Object? n) => (n == null || n.toString().isEmpty) ? '—' : n.toString();

  if (action == HistoryAction.updated && oldV != null && newV != null) {
    final out = <String>[];
    if (oldV['type'] != newV['type']) {
      out.add(l.changeLine(l.type, typeName(oldV['type']), typeName(newV['type'])));
    }
    if (oldV['amount'] != newV['amount']) {
      out.add(l.changeLine(l.amount, money(oldV['amount']), money(newV['amount'])));
    }
    if (oldV['categoryId'] != newV['categoryId']) {
      out.add(l.changeLine(l.category, name(oldV, 'category'), name(newV, 'category')));
    }
    if (oldV['subcategoryId'] != newV['subcategoryId']) {
      out.add(
        l.changeLine(
          l.subcategory,
          oldV['subcategoryId'] == null ? '—' : name(oldV, 'subcategory'),
          newV['subcategoryId'] == null ? '—' : name(newV, 'subcategory'),
        ),
      );
    }
    if (oldV['transactionDate'] != newV['transactionDate']) {
      out.add(
        l.changeLine(l.dateAndTime, dateText(oldV['transactionDate']), dateText(newV['transactionDate'])),
      );
    }
    if (oldV['notes'] != newV['notes']) {
      out.add(l.changeLine(l.notes, notesText(oldV['notes']), notesText(newV['notes'])));
    }
    return out;
  }

  // For every other action, show the values the record had at that moment.
  final v = newV ?? oldV;
  if (v == null) return const [];
  final lines = <String>[
    '${l.type}: ${typeName(v['type'])}',
    '${l.amount}: ${money(v['amount'])}',
    '${l.category}: ${name(v, 'category')}',
  ];
  if (v['subcategoryId'] != null) lines.add('${l.subcategory}: ${name(v, 'subcategory')}');
  lines.add('${l.dateAndTime}: ${dateText(v['transactionDate'])}');
  if (v['notes'] != null && v['notes'].toString().isNotEmpty) {
    lines.add('${l.notes}: ${v['notes']}');
  }
  return lines;
}
