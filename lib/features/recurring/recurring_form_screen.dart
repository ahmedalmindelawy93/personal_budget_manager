import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/context_ext.dart';
import '../../core/dates.dart';
import '../../core/enums.dart';
import '../../core/error_text.dart';
import '../../core/format.dart';
import '../../data/database/app_database.dart';
import '../../data/services/recurring_service.dart';
import '../../providers/providers.dart';
import '../../widgets/category_picker.dart';
import '../../widgets/common.dart';
import 'recurring_screen.dart';

class RecurringFormScreen extends ConsumerStatefulWidget {
  const RecurringFormScreen({super.key, this.schedule});

  final RecurringRow? schedule;

  @override
  ConsumerState<RecurringFormScreen> createState() => _RecurringFormScreenState();
}

class _RecurringFormScreenState extends ConsumerState<RecurringFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  int? _categoryId;
  int? _subcategoryId;
  Frequency _frequency = Frequency.monthly;
  late DateTime _start;
  DateTime? _end;
  bool _saving = false;

  bool get _isEdit => widget.schedule != null;

  @override
  void initState() {
    super.initState();
    final s = widget.schedule;
    if (s != null) {
      _amount.text = s.amount.toString();
      _notes.text = s.notes ?? '';
      _categoryId = s.categoryId;
      _subcategoryId = s.subcategoryId;
      _frequency = Frequency.parse(s.frequency);
      _start = s.startDate;
      _end = s.endDate;
    } else {
      _start = dateOnly(DateTime.now());
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _start = dateOnly(picked));
  }

  Future<void> _pickEnd() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _end ?? _start,
      firstDate: _start,
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _end = dateOnly(picked));
  }

  Future<void> _save() async {
    final l = context.l;
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null) {
      showSnack(context, l.errCategoryRequired);
      return;
    }
    setState(() => _saving = true);
    final service = ref.read(recurringServiceProvider);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final input = RecurringInput(
      amount: int.parse(_amount.text.trim()),
      categoryId: _categoryId!,
      subcategoryId: _subcategoryId,
      notes: _notes.text,
      frequency: _frequency,
      startDate: _start,
      endDate: _end,
    );
    try {
      if (_isEdit) {
        await service.update(widget.schedule!.id, input);
      } else {
        await service.create(input);
      }
      // Schedules that start in the past generate their due income immediately.
      final generated = await service.processDue();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text(generated > 0 ? l.scheduleSavedGenerated(generated) : l.scheduleSaved)),
      );
      navigator.pop();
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
    final cs = context.cs;

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? l.editSchedule : l.addSchedule)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextFormField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(15)],
              decoration: InputDecoration(
                labelText: '${l.amount} (${l.currencyLabel})',
                prefixIcon: const Icon(Icons.payments_outlined),
                border: const OutlineInputBorder(),
              ),
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                if (n == null || n <= 0 || n > kMaxAmount) return l.errAmountInvalid;
                return null;
              },
            ),
            const SizedBox(height: 20),
            SectionHeader(title: l.category),
            CategoryPicker(
              type: TxType.income,
              selectedId: _categoryId,
              alsoShowId: widget.schedule?.categoryId,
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
            const SizedBox(height: 20),
            SectionHeader(title: l.frequency),
            SegmentedButton<Frequency>(
              segments: [
                for (final fr in Frequency.values)
                  ButtonSegment(value: fr, label: Text(frequencyLabel(l, fr))),
              ],
              selected: {_frequency},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _frequency = s.first),
            ),
            const SizedBox(height: 20),
            AppCard(
              onTap: _pickStart,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Icon(Icons.event_rounded, color: cs.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.startDate, style: context.tt.labelMedium),
                        Text(f.date(_start), style: context.tt.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            AppCard(
              onTap: _pickEnd,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Icon(Icons.event_busy_rounded, color: cs.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.endDateOptional, style: context.tt.labelMedium),
                        Text(
                          _end == null ? l.noEndDate : f.date(_end!),
                          style: context.tt.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  if (_end != null)
                    IconButton(
                      tooltip: l.clear,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() => _end = null),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _notes,
              maxLines: 2,
              maxLength: 200,
              decoration: InputDecoration(
                labelText: l.notesOptional,
                prefixIcon: const Icon(Icons.notes_rounded),
                border: const OutlineInputBorder(),
              ),
            ),
            if (_isEdit)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  l.editScheduleHint,
                  style: context.tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(l.save),
            ),
          ],
        ),
      ),
    );
  }
}
