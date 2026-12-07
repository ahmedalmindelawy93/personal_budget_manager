import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/context_ext.dart';
import '../../core/dates.dart';
import '../../core/enums.dart';
import '../../core/error_text.dart';
import '../../core/format.dart';
import '../../core/stats.dart';
import '../../models/tx_view.dart';
import '../../providers/providers.dart';
import '../../widgets/category_picker.dart';
import '../../widgets/common.dart';
import '../../widgets/transaction_tile.dart';
import 'transaction_details_screen.dart';
import 'transaction_form_screen.dart';

/// All transactions with search and filters. Used as the second tab, and also
/// pushed (with a preset [initialFilter]) from statistics to inspect the
/// transactions behind a number.
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key, this.initialFilter = const TxFilter(), this.title, this.isRoute = false});

  final TxFilter initialFilter;
  final String? title;
  final bool isRoute;

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  late TxFilter _filter = widget.initialFilter;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.text = widget.initialFilter.query;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<TxFilter>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(initial: _filter),
    );
    if (result != null) setState(() => _filter = result);
  }

  Future<void> _showActions(TxView v) async {
    final l = context.l;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(l.viewDetails),
              onTap: () => Navigator.pop(ctx, 'details'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(l.edit),
              onTap: () => Navigator.pop(ctx, 'edit'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: ctx.fin.expense),
              title: Text(l.moveToTrash),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'details':
        _openDetails(v);
      case 'edit':
        await openTransactionForm(context, editing: v.tx);
      case 'delete':
        await _delete(v);
    }
  }

  void _openDetails(TxView v) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TransactionDetailsScreen(transactionId: v.tx.id)),
    );
  }

  Future<void> _delete(TxView v) async {
    final l = context.l;
    final repo = ref.read(transactionRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await repo.moveToTrash(v.tx.id);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(l.movedToTrash),
          action: SnackBarAction(
            label: l.undo,
            onPressed: () async {
              try {
                await repo.restore(v.tx.id);
              } catch (_) {}
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) showSnack(context, errorText(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final f = Fmt.of(context);
    final all = ref.watch(txViewsProvider);
    final filter = _filter.copyWith(query: _search.text);
    final views = applyFilter(all, filter);
    final totals = computeTotals(views.map((v) => v.tx));
    final categories = ref.watch(categoryMapProvider);

    // Flatten into day headers + rows.
    final items = <Object>[];
    DateTime? currentDay;
    for (final v in views) {
      final day = dateOnly(v.tx.transactionDate);
      if (currentDay != day) {
        currentDay = day;
        items.add(day);
      }
      items.add(v);
    }

    final chips = <Widget>[
      if (_filter.categoryId != null)
        InputChip(
          label: Text(categories[_filter.categoryId]?.nameFor(context.lang) ?? ''),
          onDeleted: () => setState(() => _filter = _filter.copyWith(categoryId: null, subcategoryId: null)),
        ),
      if (_filter.span != null)
        InputChip(
          label: Text('${f.date(_filter.span!.start)} – ${f.date(_filter.span!.lastDay)}'),
          onDeleted: () => setState(() => _filter = _filter.copyWith(span: null)),
        ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? l.transactions),
        automaticallyImplyLeading: widget.isRoute,
        actions: [
          IconButton(
            tooltip: l.filters,
            icon: Badge(
              isLabelVisible: _filter.categoryId != null || _filter.span != null,
              child: const Icon(Icons.tune_rounded),
            ),
            onPressed: _openFilters,
          ),
        ],
      ),
      floatingActionButton: widget.isRoute
          ? null
          : FloatingActionButton(
              tooltip: l.addTransaction,
              onPressed: () => openTransactionForm(context),
              child: const Icon(Icons.add_rounded),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: l.searchTransactions,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(_search.clear),
                      ),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text(l.all),
                  selected: _filter.type == null,
                  onSelected: (_) => setState(() => _filter = _filter.copyWith(type: null)),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(l.expense),
                  selected: _filter.type == TxType.expense,
                  onSelected: (_) => setState(() => _filter = _filter.copyWith(type: TxType.expense)),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(l.income),
                  selected: _filter.type == TxType.income,
                  onSelected: (_) => setState(() => _filter = _filter.copyWith(type: TxType.income)),
                ),
                for (final c in chips) ...[const SizedBox(width: 8), c],
              ],
            ),
          ),
          if (views.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.transactionCount(views.length),
                      style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant),
                    ),
                  ),
                  AmountText(
                    totals.net,
                    signed: true,
                    style: context.tt.labelLarge!.copyWith(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          Expanded(
            child: views.isEmpty
                ? EmptyState(
                    icon: Icons.receipt_long_outlined,
                    message: all.isEmpty && filter.isEmpty ? l.noTransactionsYet : l.noMatchingTransactions,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 96, top: 4),
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final item = items[i];
                      if (item is DateTime) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                          child: Text(
                            f.dayHeader(item),
                            style: context.tt.labelLarge?.copyWith(
                              color: context.cs.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                      }
                      final v = item as TxView;
                      return TransactionTile(
                        key: ValueKey(v.tx.id),
                        view: v,
                        showDate: false,
                        onTap: () => _openDetails(v),
                        onLongPress: () => _showActions(v),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});

  final TxFilter initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late TxFilter _f = widget.initial;

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5),
      initialDateRange: _f.span == null
          ? null
          : DateTimeRange(start: _f.span!.start, end: _f.span!.lastDay),
    );
    if (picked == null) return;
    setState(() {
      _f = _f.copyWith(
        span: DateSpan(dateOnly(picked.start), addDays(picked.end, 1)),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final f = Fmt.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.filters, style: context.tt.titleLarge),
              const SizedBox(height: 16),
              Text(l.category, style: context.tt.titleSmall),
              const SizedBox(height: 8),
              CategoryPicker(
                type: _f.type,
                selectedId: _f.categoryId,
                allowDeselect: true,
                onChanged: (id) => setState(() => _f = _f.copyWith(categoryId: id, subcategoryId: null)),
              ),
              if (_f.categoryId != null) ...[
                const SizedBox(height: 16),
                Text(l.subcategory, style: context.tt.titleSmall),
                const SizedBox(height: 8),
                SubcategoryPicker(
                  categoryId: _f.categoryId,
                  selectedId: _f.subcategoryId,
                  onChanged: (id) => setState(() => _f = _f.copyWith(subcategoryId: id)),
                ),
              ],
              const SizedBox(height: 16),
              Text(l.dateRange, style: context.tt.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickRange,
                    icon: const Icon(Icons.date_range_rounded),
                    label: Text(
                      _f.span == null
                          ? l.anyDate
                          : '${f.date(_f.span!.start)} – ${f.date(_f.span!.lastDay)}',
                    ),
                  ),
                  if (_f.span != null)
                    TextButton(
                      onPressed: () => setState(() => _f = _f.copyWith(span: null)),
                      child: Text(l.clear),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52)),
                      onPressed: () => Navigator.pop(
                        context,
                        _f.copyWith(categoryId: null, subcategoryId: null, span: null),
                      ),
                      child: Text(l.resetFilters),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, _f),
                      child: Text(l.apply),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
