import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/context_ext.dart';
import '../../core/dates.dart';
import '../../core/enums.dart';
import '../../core/format.dart';
import '../../core/stats.dart';
import '../../providers/providers.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/transaction_tile.dart';
import '../transactions/transaction_details_screen.dart';
import '../transactions/transaction_form_screen.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final f = Fmt.of(context);
    final overall = ref.watch(overallTotalsProvider);
    final month = ref.watch(monthTotalsProvider);
    final views = ref.watch(txViewsProvider);
    final now = ref.watch(nowProvider);
    final recent = views.take(6).toList();

    return Scaffold(
      appBar: AppBar(title: Text(l.appTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _BalanceCard(overall: overall),
          const SizedBox(height: 16),
          const _QuickActions(),
          const SizedBox(height: 20),
          SectionHeader(title: l.thisMonthTitle(f.monthYear(now))),
          _MonthSummary(totals: month),
          const SizedBox(height: 20),
          const _ChartCard(),
          const SizedBox(height: 20),
          SectionHeader(
            title: l.recentTransactions,
            trailing: TextButton(
              onPressed: () => ref.read(shellIndexProvider.notifier).state = 1,
              child: Text(l.viewAll),
            ),
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: recent.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: EmptyState(
                      icon: Icons.receipt_long_outlined,
                      message: l.noTransactionsYet,
                    ),
                  )
                : Column(
                    children: [
                      for (final v in recent)
                        TransactionTile(
                          key: ValueKey(v.tx.id),
                          view: v,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TransactionDetailsScreen(transactionId: v.tx.id),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.overall});

  final Totals overall;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final fin = context.fin;
    final balance = overall.net;
    final positive = balance >= 0;
    final base = positive ? fin.income : fin.expense;
    final container = positive ? fin.incomeContainer : fin.expenseContainer;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [container, Color.alphaBlend(base.withValues(alpha: 0.22), container)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet_rounded, color: base, size: 20),
              const SizedBox(width: 8),
              Text(
                l.overallBalance,
                style: context.tt.labelLarge?.copyWith(
                  color: context.cs.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: balance.toDouble()),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: AmountText(
                  value.round(),
                  color: base,
                  style: context.tt.displaySmall!.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l.balanceExplanation,
            style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final fin = context.fin;

    Widget button(TxType type, String label, Color bg) {
      return Expanded(
        child: FilledButton.icon(
          key: ValueKey('quick_${type.name}'),
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(60),
          ),
          onPressed: () => openTransactionForm(context, type: type),
          icon: const Icon(Icons.add_rounded, size: 26),
          label: Text(label),
        ),
      );
    }

    return Row(
      children: [
        button(TxType.expense, l.addExpenseShort, fin.expenseStrong),
        const SizedBox(width: 12),
        button(TxType.income, l.addIncomeShort, fin.incomeStrong),
      ],
    );
  }
}

class _MonthSummary extends StatelessWidget {
  const _MonthSummary({required this.totals});

  final Totals totals;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final fin = context.fin;
    return Row(
      children: [
        Expanded(
          child: _SummaryTile(label: l.income, value: totals.income, color: fin.income),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryTile(label: l.expenses, value: totals.expense, color: fin.expense),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryTile(
            label: l.netResult,
            value: totals.net,
            color: totals.net >= 0 ? fin.income : fin.expense,
            signed: true,
          ),
        ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.color,
    this.signed = false,
  });

  final String label;
  final int value;
  final Color color;
  final bool signed;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: AmountText(
                value,
                signed: signed,
                color: color,
                style: context.tt.titleSmall!.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends ConsumerWidget {
  const _ChartCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final fin = context.fin;
    final now = ref.watch(nowProvider);
    final txs = ref.watch(transactionsProvider).valueOrNull ?? const [];
    final span = DateSpan(
      DateTime(now.year, now.month - 5, 1),
      DateTime(now.year, now.month + 1, 1),
    );
    final buckets = buildBuckets(span, txs, unit: BucketUnit.month);
    final hasData = buckets.any((b) => b.income > 0 || b.expense > 0);

    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.incomeVsExpenses,
            style: context.tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            l.lastSixMonths,
            style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          if (!hasData)
            SizedBox(height: 120, child: EmptyState(icon: Icons.bar_chart_rounded, message: l.noDataForChart))
          else ...[
            IncomeExpenseBarChart(buckets: buckets, unit: BucketUnit.month),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _LegendDot(color: fin.income, label: l.income),
                const SizedBox(width: 20),
                _LegendDot(color: fin.expense, label: l.expenses),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: context.tt.labelMedium),
      ],
    );
  }
}
