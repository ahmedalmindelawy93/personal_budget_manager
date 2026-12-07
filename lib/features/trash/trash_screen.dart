import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/context_ext.dart';
import '../../core/error_text.dart';
import '../../core/format.dart';
import '../../models/tx_view.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/transaction_tile.dart';
import '../transactions/transaction_details_screen.dart';

class TrashScreen extends ConsumerWidget {
  const TrashScreen({super.key});

  Future<void> _restore(BuildContext context, WidgetRef ref, TxView v) async {
    final l = context.l;
    try {
      await ref.read(transactionRepoProvider).restore(v.tx.id);
      if (context.mounted) showSnack(context, l.transactionRestored);
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(l, e));
    }
  }

  Future<void> _deleteForever(BuildContext context, WidgetRef ref, TxView v) async {
    final l = context.l;
    final ok = await confirmDialog(
      context,
      title: l.deleteForeverTitle,
      message: l.deleteForeverMessage,
      confirmLabel: l.deleteForever,
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(transactionRepoProvider).deletePermanently(v.tx.id);
      if (context.mounted) showSnack(context, l.deletedPermanently);
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(l, e));
    }
  }

  Future<void> _emptyTrash(BuildContext context, WidgetRef ref, int count) async {
    final l = context.l;
    final ok = await confirmDialog(
      context,
      title: l.emptyTrashTitle,
      message: l.emptyTrashMessage(count),
      confirmLabel: l.emptyTrash,
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(transactionRepoProvider).emptyTrash();
      if (context.mounted) showSnack(context, l.trashEmptied);
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(l, e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final f = Fmt.of(context);
    final views = ref.watch(trashViewsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.trash),
        actions: [
          TextButton.icon(
            onPressed: views.isEmpty ? null : () => _emptyTrash(context, ref, views.length),
            icon: const Icon(Icons.delete_sweep_outlined),
            label: Text(l.emptyTrash),
          ),
        ],
      ),
      body: views.isEmpty
          ? EmptyState(icon: Icons.delete_outline_rounded, message: l.trashEmpty)
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: views.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Text(
                      l.trashHint,
                      style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant),
                    ),
                  );
                }
                final v = views[i - 1];
                final deletedAt = v.tx.deletedAt;
                return AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      TransactionTile(
                        view: v,
                        subtitleOverride: deletedAt == null ? null : l.deletedOn(f.dateTime(deletedAt)),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => TransactionDetailsScreen(transactionId: v.tx.id),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextButton.icon(
                                onPressed: () => _restore(context, ref, v),
                                icon: const Icon(Icons.restore_from_trash_rounded),
                                label: Text(l.restore),
                              ),
                            ),
                            Expanded(
                              child: TextButton.icon(
                                style: TextButton.styleFrom(foregroundColor: context.fin.expense),
                                onPressed: () => _deleteForever(context, ref, v),
                                icon: const Icon(Icons.delete_forever_rounded),
                                label: Text(l.deleteForever),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
