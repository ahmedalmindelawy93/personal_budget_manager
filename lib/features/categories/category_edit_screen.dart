import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_icons.dart';
import '../../core/context_ext.dart';
import '../../core/enums.dart';
import '../../core/error_text.dart';
import '../../data/database/app_database.dart';
import '../../models/tx_view.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';

/// Create ([category] == null, [type] given) or edit a category and its subcategories.
class CategoryEditScreen extends ConsumerStatefulWidget {
  const CategoryEditScreen({super.key, this.category, this.type});

  final CategoryRow? category;
  final TxType? type;

  @override
  ConsumerState<CategoryEditScreen> createState() => _CategoryEditScreenState();
}

class _CategoryEditScreenState extends ConsumerState<CategoryEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameAr;
  late final TextEditingController _nameEn;
  late String _icon;
  late int _color;
  late bool _active;
  bool _saving = false;

  bool get _isEdit => widget.category != null;
  TxType get _type => widget.category?.txType ?? widget.type ?? TxType.expense;

  @override
  void initState() {
    super.initState();
    final c = widget.category;
    _nameAr = TextEditingController(text: c?.nameAr ?? '');
    _nameEn = TextEditingController(text: c?.nameEn ?? '');
    _icon = c?.icon ?? 'category';
    _color = c?.color ?? kCategoryColors[8];
    _active = c?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameAr.dispose();
    _nameEn.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.l;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final repo = ref.read(categoryRepoProvider);
    final navigator = Navigator.of(context);
    try {
      if (_isEdit) {
        await repo.updateCategory(
          widget.category!.id,
          nameAr: _nameAr.text,
          nameEn: _nameEn.text,
          icon: _icon,
          color: _color,
          isActive: _active,
        );
        if (mounted) showSnack(context, l.categorySaved);
        navigator.pop();
      } else {
        final id = await repo.createCategory(
          nameAr: _nameAr.text,
          nameEn: _nameEn.text,
          type: _type,
          icon: _icon,
          color: _color,
        );
        final row = await repo.getCategory(id);
        if (!mounted) return;
        if (row == null) {
          navigator.pop();
          return;
        }
        // Continue in edit mode so subcategories can be added right away.
        navigator.pushReplacement(
          MaterialPageRoute(builder: (_) => CategoryEditScreen(category: row)),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, errorText(l, e));
    }
  }

  Future<void> _delete() async {
    final l = context.l;
    final ok = await confirmDialog(
      context,
      title: l.deleteCategoryTitle,
      message: l.deleteCategoryMessage,
      confirmLabel: l.delete,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final navigator = Navigator.of(context);
    try {
      await ref.read(categoryRepoProvider).deleteCategory(widget.category!.id);
      navigator.pop();
    } catch (e) {
      if (mounted) showSnack(context, errorText(l, e));
    }
  }

  Future<void> _editSub(SubcategoryRow? sub) async {
    final l = context.l;
    final ar = TextEditingController(text: sub?.nameAr ?? '');
    final en = TextEditingController(text: sub?.nameEn ?? '');
    final repo = ref.read(categoryRepoProvider);
    final categoryId = widget.category!.id;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(sub == null ? l.addSubcategory : l.editSubcategory),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ar,
              textDirection: TextDirection.rtl,
              decoration: InputDecoration(labelText: l.nameArabic, border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: en,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: l.nameEnglish, border: const OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.save),
          ),
        ],
      ),
    );
    if (saved != true) {
      ar.dispose();
      en.dispose();
      return;
    }
    try {
      if (sub == null) {
        await repo.createSubcategory(categoryId: categoryId, nameAr: ar.text, nameEn: en.text);
      } else {
        await repo.updateSubcategory(sub.id, nameAr: ar.text, nameEn: en.text, isActive: sub.isActive);
      }
    } catch (e) {
      if (mounted) showSnack(context, errorText(l, e));
    } finally {
      ar.dispose();
      en.dispose();
    }
  }

  Future<void> _deleteSub(SubcategoryRow sub) async {
    final l = context.l;
    final ok = await confirmDialog(
      context,
      title: l.deleteSubcategoryTitle,
      message: l.deleteSubcategoryMessage,
      confirmLabel: l.delete,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(categoryRepoProvider).deleteSubcategory(sub.id);
    } catch (e) {
      if (mounted) showSnack(context, errorText(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final cs = context.cs;
    final subs = _isEdit
        ? (ref.watch(subcategoriesProvider).valueOrNull ?? const <SubcategoryRow>[])
            .where((s) => s.categoryId == widget.category!.id)
            .toList()
        : const <SubcategoryRow>[];

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? l.editCategory : l.addCategory)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Color(_color).withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(iconFor(_icon), size: 36, color: Color(_color)),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Chip(
                label: Text(_type.isIncome ? l.income : l.expense),
                avatar: Icon(
                  _type.isIncome ? Icons.south_west_rounded : Icons.north_east_rounded,
                  size: 16,
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameAr,
              textDirection: TextDirection.rtl,
              decoration: InputDecoration(labelText: l.nameArabic, border: const OutlineInputBorder()),
              validator: (v) => (v == null || v.trim().isEmpty) ? l.errNameRequired : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameEn,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: l.nameEnglish, border: const OutlineInputBorder()),
              validator: (v) => (v == null || v.trim().isEmpty) ? l.errNameRequired : null,
            ),
            const SizedBox(height: 20),
            Text(l.icon, style: context.tt.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in kCategoryIcons.entries)
                  InkResponse(
                    onTap: () => setState(() => _icon = entry.key),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: entry.key == _icon
                            ? Color(_color).withValues(alpha: 0.2)
                            : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: entry.key == _icon ? Color(_color) : Colors.transparent,
                          width: 1.6,
                        ),
                      ),
                      child: Icon(entry.value, color: entry.key == _icon ? Color(_color) : cs.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text(l.color, style: context.tt.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final c in kCategoryColors)
                  InkResponse(
                    onTap: () => setState(() => _color = c),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: c == _color ? cs.onSurface : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: c == _color ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.active),
              subtitle: Text(l.inactiveCategoryHint),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(l.save),
            ),
            if (_isEdit) ...[
              const SizedBox(height: 28),
              SectionHeader(
                title: l.subcategories,
                trailing: TextButton.icon(
                  onPressed: () => _editSub(null),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l.addSubcategory),
                ),
              ),
              if (subs.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(l.noSubcategories, style: TextStyle(color: cs.onSurfaceVariant)),
                )
              else
                for (final s in subs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: Opacity(
                        opacity: s.isActive ? 1 : 0.55,
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () => _editSub(s),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  child: Text(s.nameFor(context.lang)),
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: l.edit,
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _editSub(s),
                            ),
                            IconButton(
                              tooltip: l.delete,
                              icon: Icon(Icons.delete_outline, color: context.fin.expense),
                              onPressed: () => _deleteSub(s),
                            ),
                            Switch(
                              value: s.isActive,
                              onChanged: (v) => ref.read(categoryRepoProvider).setSubcategoryActive(s.id, v),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  foregroundColor: context.fin.expense,
                ),
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: Text(l.deleteCategory),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
