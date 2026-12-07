import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/context_ext.dart';
import '../../core/dates.dart';
import '../../core/enums.dart';
import '../../core/format.dart';
import '../../core/stats.dart';
import '../../data/database/app_database.dart';
import '../../models/tx_view.dart';
import '../../providers/providers.dart';
import '../../widgets/category_picker.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../transactions/transactions_screen.dart';

class StatisticsScreen extends ConsumerStatefulWidget {
  const StatisticsScreen({super.key});

  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen> {
  StatsPeriod _period = StatsPeriod.month;
  DateTime _anchor = DateTime.now();
  DateSpan? _custom;
  TxType? _type;
  int? _categoryId;
  int? _subcategoryId;

  int get _weekStart => context.isAr ? DateTime.saturday : DateTime.monday;

  DateSpan get _span => spanFor(_period, _anchor, custom: _custom, weekStart: _weekStart);

  TxFilter get _filter => TxFilter(
        type: _type,
        categoryId: _categoryId,
        subcategoryId: _subcategoryId,
        span: _span,
      );

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final span = _custom ?? _span;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5),
      initialDateRange: DateTimeRange(start: span.start, end: span.lastDay),
    );
    if (picked == null) return;
    setState(() {
      _period = StatsPeriod.custom;
      _custom = DateSpan(dateOnly(picked.start), addDays(picked.end, 1));
    });
  }

  Future<void> _pickAnchorDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _anchor,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _anchor = picked);
  }

  String _periodLabel(Fmt f, DateSpan span) {
    switch (_period) {
      case StatsPeriod.day:
        return f.dayHeader(span.start);
      case StatsPeriod.week:
        return '${f.dayMonth(span.start)} – ${f.dayMonth(span.lastDay)}';
      case StatsPeriod.month:
        return f.monthYear(span.start);
      case StatsPeriod.year:
        return f.year(span.start);
      case StatsPeriod.custom:
        return '${f.date(span.start)} – ${f.date(span.lastDay)}';
    }
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<(TxType?, int?, int?)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _StatsFilterSheet(type: _type, categoryId: _categoryId, subcategoryId: _subcategoryId),
    );
    if (result != null) {
      setState(() {
        _type = result.$1;
        _categoryId = result.$2;
        _subcategoryId = result.$3;
      });
    }
  }

  void _inspect({TxType? type, int? categoryId, String? title}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TransactionsScreen(
          isRoute: true,
          title: title ?? context.l.underlyingTransactions,
          initialFilter: _filter.copyWith(
            type: type ?? _type,
            categoryId: categoryId ?? _categoryId,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final f = Fmt.of(context);
    final fin = context.fin;
    final lang = context.lang;
    final span = _span;
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    final allViews = ref.watch(txViewsProvider);
    final categories = ref.watch(categoryMapProvider);
    final views = applyFilter(allViews, _filter);
    final rows = views.map((v) => v.tx).toList();
    final totals = computeTotals(rows);
    final unit = bucketUnitFor(span);
    final buckets = buildBuckets(span, rows, unit: unit);

    final expenseCats = categoryTotals(rows, TxType.expense);
    final incomeCats = categoryTotals(rows, TxType.income);
    final days = span.days;
    final avgDailyExpense = totals.expense ~/ days;
    int largest(TxType t) {
      var m = 0;
      for (final r in rows) {
        if (r.type == t.name && r.amount > m) m = r.amount;
      }
      return m;
    }

    final hasCategoryFilter = _categoryId != null;
    final activeFilterCount =
        (_type != null ? 1 : 0) + (hasCategoryFilter ? 1 : 0) + (_subcategoryId != null ? 1 : 0);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.statistics),
        actions: [
          IconButton(
            tooltip: l.filters,
            onPressed: _openFilters,
            icon: Badge(
              isLabelVisible: activeFilterCount > 0,
              label: Text('$activeFilterCount'),
              child: const Icon(Icons.tune_rounded),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // Period selector
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final p in StatsPeriod.values) ...[
                  ChoiceChip(
                    label: Text(switch (p) {
                      StatsPeriod.day => l.periodDay,
                      StatsPeriod.week => l.periodWeek,
                      StatsPeriod.month => l.periodMonth,
                      StatsPeriod.year => l.periodYear,
                      StatsPeriod.custom => l.periodCustom,
                    }),
                    selected: _period == p,
                    onSelected: (_) {
                      if (p == StatsPeriod.custom) {
                        _pickCustomRange();
                      } else {
                        setState(() => _period = p);
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Period navigator
          Row(
            children: [
              IconButton(
                tooltip: l.previous,
                onPressed: _period == StatsPeriod.custom
                    ? null
                    : () => setState(() => _anchor = shiftAnchor(_period, _anchor, -1)),
                icon: Icon(isRtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded),
              ),
              Expanded(
                child: TextButton(
                  onPressed: _period == StatsPeriod.custom ? _pickCustomRange : _pickAnchorDate,
                  child: Text(
                    _periodLabel(f, span),
                    textAlign: TextAlign.center,
                    style: context.tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              IconButton(
                tooltip: l.next,
                onPressed: _period == StatsPeriod.custom
                    ? null
                    : () => setState(() => _anchor = shiftAnchor(_period, _anchor, 1)),
                icon: Icon(isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded),
              ),
            ],
          ),
          if (activeFilterCount > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  if (_type != null)
                    InputChip(
                      label: Text(_type == TxType.income ? l.income : l.expense),
                      onDeleted: () => setState(() => _type = null),
                    ),
                  if (_categoryId != null)
                    InputChip(
                      label: Text(categories[_categoryId]?.nameFor(lang) ?? ''),
                      onDeleted: () => setState(() {
                        _categoryId = null;
                        _subcategoryId = null;
                      }),
                    ),
                  if (_subcategoryId != null)
                    InputChip(
                      label: Text(
                        ref.watch(subcategoryMapProvider)[_subcategoryId]?.nameFor(lang) ?? '',
                      ),
                      onDeleted: () => setState(() => _subcategoryId = null),
                    ),
                ],
              ),
            ),
          // Totals
          Row(
            children: [
              Expanded(child: _StatTile(label: l.totalIncome, value: totals.income, color: fin.income)),
              const SizedBox(width: 8),
              Expanded(child: _StatTile(label: l.totalExpenses, value: totals.expense, color: fin.expense)),
            ],
          ),
          const SizedBox(height: 8),
          _StatTile(
            label: l.netBalance,
            value: totals.net,
            color: totals.net >= 0 ? fin.income : fin.expense,
            signed: true,
            large: true,
          ),
          const SizedBox(height: 16),
          if (totals.count == 0)
            AppCard(
              child: SizedBox(
                height: 160,
                child: EmptyState(icon: Icons.insights_rounded, message: l.noDataForPeriod),
              ),
            )
          else ...[
            // Over time
            AppCard(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.incomeVsExpenses,
                    style: context.tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                  IncomeExpenseBarChart(
                    buckets: buckets,
                    unit: unit,
                    weekdayLabels: days <= 7 && unit == BucketUnit.day,
                    showIncome: _type != TxType.expense,
                    showExpense: _type != TxType.income,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_type != TxType.expense) _Dot(color: fin.income, label: l.income),
                      if (_type == null) const SizedBox(width: 20),
                      if (_type != TxType.income) _Dot(color: fin.expense, label: l.expenses),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_type != TxType.income && expenseCats.isNotEmpty)
              _DistributionCard(
                title: l.expenseDistribution,
                totals: expenseCats,
                categories: categories,
                onTapCategory: (id) => _inspect(type: TxType.expense, categoryId: id),
              ),
            if (_type != TxType.income && expenseCats.isNotEmpty) const SizedBox(height: 16),
            if (_type != TxType.expense && incomeCats.isNotEmpty)
              _DistributionCard(
                title: l.incomeDistribution,
                totals: incomeCats,
                categories: categories,
                onTapCategory: (id) => _inspect(type: TxType.income, categoryId: id),
              ),
            if (_type != TxType.expense && incomeCats.isNotEmpty) const SizedBox(height: 16),
            if (_type != TxType.income && expenseCats.isNotEmpty) ...[
              _TopSpendingCard(
                totals: expenseCats,
                categories: categories,
                totalExpense: totals.expense,
                onTapCategory: (id) => _inspect(type: TxType.expense, categoryId: id),
              ),
              const SizedBox(height: 16),
            ],
            // Activity summary
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.activitySummary,
                    style: context.tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  _SummaryLine(label: l.transactionsRecorded, value: '${totals.count}'),
                  _SummaryLine(label: l.incomeTransactions, value: '${totals.incomeCount}'),
                  _SummaryLine(label: l.expenseTransactions, value: '${totals.expenseCount}'),
                  _SummaryLine(label: l.averageDailyExpense, value: f.money(avgDailyExpense)),
                  if (totals.expenseCount > 0)
                    _SummaryLine(label: l.largestExpense, value: f.money(largest(TxType.expense))),
                  if (totals.incomeCount > 0)
                    _SummaryLine(label: l.largestIncome, value: f.money(largest(TxType.income))),
                ],
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: () => _inspect(),
              icon: const Icon(Icons.list_alt_rounded),
              label: Text(l.viewTransactions(totals.count)),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
    this.signed = false,
    this.large = false,
  });

  final String label;
  final int value;
  final Color color;
  final bool signed;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: color.withValues(alpha: 0.08),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: AmountText(
                value,
                signed: signed,
                color: color,
                style: (large ? context.tt.headlineSmall : context.tt.titleMedium)!
                    .copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, required this.label});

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

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(color: context.cs.onSurfaceVariant))),
          Text(
            value,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Donut + legend. The legend shows exact amounts and percentages; small
/// categories beyond the top six are grouped into "Other categories".
class _DistributionCard extends StatelessWidget {
  const _DistributionCard({
    required this.title,
    required this.totals,
    required this.categories,
    required this.onTapCategory,
  });

  final String title;
  final List<CategoryTotal> totals;
  final Map<int, CategoryRow> categories;
  final ValueChanged<int> onTapCategory;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final f = Fmt.of(context);
    final lang = context.lang;
    final total = totals.fold<int>(0, (s, e) => s + e.amount);
    const maxSlices = 6;
    final top = totals.take(maxSlices).toList();
    final restSum = totals.skip(maxSlices).fold<int>(0, (s, e) => s + e.amount);

    final slices = <PieSlice>[
      for (final t in top)
        PieSlice(
          label: categories[t.categoryId]?.nameFor(lang) ?? '',
          value: t.amount,
          color: Color(categories[t.categoryId]?.color ?? 0xFF64748B),
        ),
      if (restSum > 0)
        PieSlice(label: l.otherCategories, value: restSum, color: context.cs.outline),
    ];

    String percent(int v) => total == 0 ? '0%' : '${(v * 100 / total).toStringAsFixed(1)}%';

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: context.tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          Center(child: DonutChart(slices: slices, centerText: f.compact(total))),
          const SizedBox(height: 12),
          for (var i = 0; i < slices.length; i++)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: i < top.length ? () => onTapCategory(top[i].categoryId) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(color: slices[i].color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(slices[i].label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    Text(
                      f.money(slices[i].value),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    SizedBox(
                      width: 56,
                      child: Text(
                        percent(slices[i].value),
                        textAlign: TextAlign.end,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(color: context.cs.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TopSpendingCard extends StatelessWidget {
  const _TopSpendingCard({
    required this.totals,
    required this.categories,
    required this.totalExpense,
    required this.onTapCategory,
  });

  final List<CategoryTotal> totals;
  final Map<int, CategoryRow> categories;
  final int totalExpense;
  final ValueChanged<int> onTapCategory;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final f = Fmt.of(context);
    final top = totals.take(5).toList();
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.highestSpendingCategories,
            style: context.tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          for (final t in top)
            if (categories[t.categoryId] != null)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onTapCategory(t.categoryId),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CategoryAvatar(category: categories[t.categoryId]!, size: 32),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              categories[t.categoryId]!.nameFor(context.lang),
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            f.money(t.amount),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: totalExpense == 0 ? 0 : t.amount / totalExpense,
                          minHeight: 8,
                          color: Color(categories[t.categoryId]!.color),
                          backgroundColor: context.cs.surfaceContainerHighest,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _StatsFilterSheet extends StatefulWidget {
  const _StatsFilterSheet({required this.type, required this.categoryId, required this.subcategoryId});

  final TxType? type;
  final int? categoryId;
  final int? subcategoryId;

  @override
  State<_StatsFilterSheet> createState() => _StatsFilterSheetState();
}

class _StatsFilterSheetState extends State<_StatsFilterSheet> {
  late TxType? _type = widget.type;
  late int? _categoryId = widget.categoryId;
  late int? _subcategoryId = widget.subcategoryId;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.filters, style: context.tt.titleLarge),
            const SizedBox(height: 16),
            Text(l.transactionType, style: context.tt.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<TxType?>(
              segments: [
                ButtonSegment(value: null, label: Text(l.all)),
                ButtonSegment(value: TxType.expense, label: Text(l.expense)),
                ButtonSegment(value: TxType.income, label: Text(l.income)),
              ],
              selected: {_type},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() {
                _type = s.first;
                // Drop a category that no longer matches the chosen type.
                _categoryId = null;
                _subcategoryId = null;
              }),
            ),
            const SizedBox(height: 16),
            Text(l.category, style: context.tt.titleSmall),
            const SizedBox(height: 8),
            CategoryPicker(
              type: _type,
              selectedId: _categoryId,
              allowDeselect: true,
              onChanged: (id) => setState(() {
                _categoryId = id;
                _subcategoryId = null;
              }),
            ),
            if (_categoryId != null) ...[
              const SizedBox(height: 16),
              Text(l.subcategory, style: context.tt.titleSmall),
              const SizedBox(height: 8),
              SubcategoryPicker(
                categoryId: _categoryId,
                selectedId: _subcategoryId,
                onChanged: (id) => setState(() => _subcategoryId = id),
              ),
            ],
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52)),
                    onPressed: () => Navigator.pop<(TxType?, int?, int?)>(context, (null, null, null)),
                    child: Text(l.resetFilters),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () =>
                        Navigator.pop<(TxType?, int?, int?)>(context, (_type, _categoryId, _subcategoryId)),
                    child: Text(l.apply),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
