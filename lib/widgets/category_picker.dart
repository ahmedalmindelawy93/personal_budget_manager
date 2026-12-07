import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_icons.dart';
import '../core/context_ext.dart';
import '../core/enums.dart';
import '../data/database/app_database.dart';
import '../models/tx_view.dart';
import '../providers/providers.dart';

/// Wrap of category chips. When [type] is null, income and expense categories
/// are shown in two labelled groups (used by filters).
class CategoryPicker extends ConsumerWidget {
  const CategoryPicker({
    super.key,
    required this.type,
    required this.selectedId,
    required this.onChanged,
    this.alsoShowId,
    this.allowDeselect = false,
  });

  final TxType? type;
  final int? selectedId;
  final ValueChanged<int?> onChanged;

  /// An inactive category that must still be shown (e.g. when editing).
  final int? alsoShowId;
  final bool allowDeselect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(categoriesProvider).valueOrNull ?? const <CategoryRow>[];
    bool visible(CategoryRow c) => c.isActive || c.id == alsoShowId || c.id == selectedId;

    Widget wrapFor(TxType t) {
      final list = all.where((c) => c.type == t.name && visible(c)).toList();
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in list)
            _CategoryChip(
              category: c,
              selected: c.id == selectedId,
              onTap: () {
                if (c.id == selectedId) {
                  if (allowDeselect) onChanged(null);
                } else {
                  onChanged(c.id);
                }
              },
            ),
        ],
      );
    }

    if (type != null) return wrapFor(type!);

    final l = context.l;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.expense, style: context.tt.labelLarge),
        const SizedBox(height: 8),
        wrapFor(TxType.expense),
        const SizedBox(height: 16),
        Text(l.income, style: context.tt.labelLarge),
        const SizedBox(height: 8),
        wrapFor(TxType.income),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.category, required this.selected, required this.onTap});

  final CategoryRow category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.color);
    final cs = context.cs;
    return Semantics(
      button: true,
      selected: selected,
      label: category.nameFor(context.lang),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.18) : cs.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : Colors.transparent,
            width: 1.6,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(iconFor(category.icon), size: 20, color: color),
                const SizedBox(width: 8),
                Text(
                  category.nameFor(context.lang),
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: cs.onSurface,
                  ),
                ),
                if (!category.isActive) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.visibility_off_outlined, size: 14, color: cs.outline),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Optional subcategory chips for [categoryId]. Tapping the selected chip clears it.
class SubcategoryPicker extends ConsumerWidget {
  const SubcategoryPicker({
    super.key,
    required this.categoryId,
    required this.selectedId,
    required this.onChanged,
  });

  final int? categoryId;
  final int? selectedId;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (categoryId == null) return const SizedBox.shrink();
    final all = ref.watch(subcategoriesProvider).valueOrNull ?? const <SubcategoryRow>[];
    final list = all
        .where((s) => s.categoryId == categoryId && (s.isActive || s.id == selectedId))
        .toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final s in list)
          ChoiceChip(
            label: Text(s.nameFor(context.lang)),
            selected: s.id == selectedId,
            onSelected: (sel) => onChanged(sel ? s.id : null),
          ),
      ],
    );
  }
}
