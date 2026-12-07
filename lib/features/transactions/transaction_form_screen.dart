import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/calculator.dart';
import '../../core/context_ext.dart';
import '../../core/enums.dart';
import '../../core/error_text.dart';
import '../../core/format.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../models/tx_view.dart';
import '../../providers/providers.dart';
import '../../widgets/amount_keypad.dart';
import '../../widgets/category_picker.dart';
import '../../widgets/common.dart';

/// Opens the add/edit form. Returns true when something was saved.
Future<bool?> openTransactionForm(
  BuildContext context, {
  TxType type = TxType.expense,
  TransactionRow? editing,
}) {
  return Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => TransactionFormScreen(type: type, editing: editing)),
  );
}

class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({super.key, this.type = TxType.expense, this.editing});

  final TxType type;
  final TransactionRow? editing;

  @override
  ConsumerState<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  late TxType _type;
  String _expr = '';
  int? _categoryId;
  int? _subcategoryId;
  late DateTime _date;
  final _notes = TextEditingController();
  bool _saving = false;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _type = e.txType;
      _expr = e.amount.toString();
      _categoryId = e.categoryId;
      _subcategoryId = e.subcategoryId;
      _date = e.transactionDate;
      _notes.text = e.notes ?? '';
    } else {
      _type = widget.type;
      _date = DateTime.now();
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _onKey(String key) {
    setState(() => _expr = AmountCalculator.press(_expr, key));
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (!mounted) return;
    setState(() {
      _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        time?.hour ?? _date.hour,
        time?.minute ?? _date.minute,
      );
    });
  }

  Future<void> _save() async {
    final l = context.l;
    final amount = AmountCalculator.evaluate(_expr);
    if (amount == null || amount <= 0) {
      showSnack(context, l.errAmountInvalid);
      return;
    }
    final categoryId = _categoryId;
    if (categoryId == null) {
      showSnack(context, l.errCategoryRequired);
      return;
    }
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final repo = ref.read(transactionRepoProvider);
    final input = TransactionInput(
      type: _type,
      amount: amount,
      categoryId: categoryId,
      subcategoryId: _subcategoryId,
      date: _date,
      notes: _notes.text,
    );
    try {
      if (_isEdit) {
        await repo.update(widget.editing!.id, input);
      } else {
        await repo.create(input);
      }
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(l.transactionSaved)));
      navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, errorText(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final f = Fmt.of(context);
    final fin = context.fin;
    final cs = context.cs;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final accent = _type.isIncome ? fin.income : fin.expense;
    final result = AmountCalculator.evaluate(_expr);
    final hasOp = AmountCalculator.hasOperator(_expr);

    final title = _isEdit
        ? l.editTransaction
        : (_type.isIncome ? l.addIncome : l.addExpense);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  if (!_isEdit)
                    SegmentedButton<TxType>(
                      segments: [
                        ButtonSegment(
                          value: TxType.expense,
                          label: Text(l.expense),
                          icon: const Icon(Icons.north_east_rounded),
                        ),
                        ButtonSegment(
                          value: TxType.income,
                          label: Text(l.income),
                          icon: const Icon(Icons.south_west_rounded),
                        ),
                      ],
                      selected: {_type},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) => setState(() {
                        _type = s.first;
                        _categoryId = null;
                        _subcategoryId = null;
                      }),
                    ),
                  const SizedBox(height: 12),
                  _AmountDisplay(
                    expr: _expr,
                    result: result,
                    showResult: hasOp,
                    color: accent,
                    f: f,
                  ),
                  const SizedBox(height: 16),
                  SectionHeader(title: l.category),
                  CategoryPicker(
                    type: _type,
                    selectedId: _categoryId,
                    alsoShowId: widget.editing?.categoryId,
                    onChanged: (id) => setState(() {
                      _categoryId = id;
                      _subcategoryId = null;
                    }),
                  ),
                  if (_categoryId != null) ...[
                    const SizedBox(height: 12),
                    SubcategoryPicker(
                      categoryId: _categoryId,
                      selectedId: _subcategoryId,
                      onChanged: (id) => setState(() => _subcategoryId = id),
                    ),
                  ],
                  const SizedBox(height: 16),
                  AppCard(
                    onTap: _pickDate,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        Icon(Icons.event_rounded, color: cs.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l.dateAndTime, style: context.tt.labelMedium),
                              Text(
                                f.dateTime(_date),
                                style: context.tt.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.edit_calendar_outlined, color: cs.outline),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _notes,
                    minLines: 1,
                    maxLines: 3,
                    maxLength: 200,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: l.notesOptional,
                      prefixIcon: const Icon(Icons.notes_rounded),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: cs.surfaceContainer,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!keyboardOpen) AmountKeypad(onKey: _onKey),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('save_transaction'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _type.isIncome ? fin.incomeStrong : fin.expenseStrong,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.check_rounded),
                      label: Text(l.save),
                    ),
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

class _AmountDisplay extends StatelessWidget {
  const _AmountDisplay({
    required this.expr,
    required this.result,
    required this.showResult,
    required this.color,
    required this.f,
  });

  final String expr;
  final int? result;
  final bool showResult;
  final Color color;
  final Fmt f;

  String _prettyExpression() {
    if (expr.isEmpty) return '';
    final pretty = expr.replaceAllMapped(RegExp(r'\d+(\.\d*)?'), (m) {
      final text = m.group(0)!;
      final dot = text.indexOf('.');
      final intPart = dot >= 0 ? text.substring(0, dot) : text;
      final rest = dot >= 0 ? text.substring(dot) : '';
      return '${f.number(int.parse(intPart))}$rest';
    });
    return pretty.replaceAll('-', '−');
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final big = result ?? 0;
    return AppCard(
      color: color.withValues(alpha: 0.10),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.amount, style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 120),
              child: FittedBox(
                key: ValueKey(big),
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: AmountText(
                  big,
                  color: color,
                  style: context.tt.displaySmall!.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
          if (showResult) ...[
            const SizedBox(height: 6),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                _prettyExpression(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.tt.titleMedium?.copyWith(color: context.cs.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
