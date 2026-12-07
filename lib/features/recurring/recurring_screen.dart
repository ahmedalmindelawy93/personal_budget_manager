import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/context_ext.dart';
import '../../core/enums.dart';
import '../../core/error_text.dart';
import '../../core/format.dart';
import '../../data/database/app_database.dart';
import '../../data/services/recurring_service.dart';
import '../../l10n/app_localizations.dart';
import '../../models/tx_view.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';
import 'recurring_form_screen.dart';

String frequencyLabel(AppLocalizations l, Frequency f) => switch (f) {
      Frequency.daily => l.freqDaily,
      Frequency.weekly => l.freqWeekly,
      Frequency.monthly => l.freqMonthly,
      Frequency.yearly => l.freqYearly,
    };

class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final list = ref.watch(recurringProvider).valueOrNull ?? const <RecurringRow>[];
    final cats = ref.watch(categoryMapProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l.recurringIncome)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const RecurringFormScreen()),
        ),
        icon: const Icon(Icons.add_rounded),
        label: Text(l.addSchedule),
      ),
      body: list.isEmpty
          ? EmptyState(icon: Icons.autorenew_rounded, message: l.noSchedules)
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) => _ScheduleCard(row: list[i], category: cats[list[i].categoryId]),
            ),
    );
  }
}

class _ScheduleCard extends ConsumerWidget {
  const _ScheduleCard({required this.row, required this.category});

  final RecurringRow row;
  final CategoryRow? category;

  Future<void> _run(BuildContext context, Future<void> Function() action) async {
    final l = context.l;
    try {
      await action();
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(l, e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final f = Fmt.of(context);
    final fin = context.fin;
    final service = ref.read(recurringServiceProvider);
    final status = ScheduleStatus.parse(row.status);
    final ended = status == ScheduleStatus.active && RecurringService.hasEnded(row);
    final freq = Frequency.parse(row.frequency);

    final (statusLabel, statusColor) = switch (status) {
      ScheduleStatus.active => (ended ? l.statusEnded : l.statusActive, ended ? context.cs.outline : fin.income),
      ScheduleStatus.paused => (l.statusPaused, Colors.orange),
      ScheduleStatus.cancelled => (l.statusCancelled, fin.expense),
    };

    final cancelled = status == ScheduleStatus.cancelled;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Opacity(
        opacity: cancelled ? 0.6 : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (category != null) CategoryAvatar(category: category!, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category?.nameFor(context.lang) ?? '—',
                        style: context.tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        frequencyLabel(l, freq),
                        style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                AmountText(
                  row.amount,
                  signed: true,
                  style: context.tt.titleSmall!.copyWith(fontWeight: FontWeight.w800),
                ),
                if (!cancelled)
                  PopupMenuButton<String>(
                    onSelected: (v) async {
                      switch (v) {
                        case 'edit':
                          await Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => RecurringFormScreen(schedule: row)),
                          );
                        case 'pause':
                          await _run(context, () => service.pause(row.id));
                        case 'resume':
                          await _run(context, () async {
                            await service.resume(row.id);
                            await service.processDue();
                          });
                        case 'cancel':
                          final ok = await confirmDialog(
                            context,
                            title: l.cancelScheduleTitle,
                            message: l.cancelScheduleMessage,
                            confirmLabel: l.cancelSchedule,
                            destructive: true,
                          );
                          if (ok && context.mounted) {
                            await _run(context, () => service.cancel(row.id));
                          }
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'edit', child: Text(l.edit)),
                      if (status == ScheduleStatus.active)
                        PopupMenuItem(value: 'pause', child: Text(l.pause)),
                      if (status == ScheduleStatus.paused)
                        PopupMenuItem(value: 'resume', child: Text(l.resume)),
                      PopupMenuItem(value: 'cancel', child: Text(l.cancelSchedule)),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(color: statusColor, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
                Text(
                  '${l.startsOn}: ${f.date(row.startDate)}',
                  style: context.tt.bodySmall,
                ),
                if (row.endDate != null)
                  Text('${l.endsOn}: ${f.date(row.endDate!)}', style: context.tt.bodySmall),
              ],
            ),
            if (status == ScheduleStatus.active && !ended)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${l.nextOccurrence}: ${f.date(row.nextGenerationDate)}',
                  style: context.tt.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            if (row.lastProcessedDate != null)
              Text(
                '${l.lastGenerated}: ${f.date(row.lastProcessedDate!)}',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant),
              ),
          ],
        ),
      ),
    );
  }
}
