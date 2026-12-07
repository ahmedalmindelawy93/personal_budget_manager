import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/context_ext.dart';
import '../../core/enums.dart';
import '../../data/database/app_database.dart';
import '../../models/tx_view.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';
import 'category_edit_screen.dart';

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.categories),
          bottom: TabBar(
            tabs: [
              Tab(text: l.expense),
              Tab(text: l.income),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _CategoryList(type: TxType.expense),
            _CategoryList(type: TxType.income),
          ],
        ),
      ),
    );
  }
}

class _CategoryList extends ConsumerWidget {
  const _CategoryList({required this.type});

  final TxType type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final all = ref.watch(categoriesProvider).valueOrNull ?? const <CategoryRow>[];
    final subs = ref.watch(subcategoriesProvider).valueOrNull ?? const <SubcategoryRow>[];
    final list = all.where((c) => c.type == type.name).toList();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => CategoryEditScreen(type: type)),
        ),
        icon: const Icon(Icons.add_rounded),
        label: Text(l.addCategory),
      ),
      body: list.isEmpty
          ? EmptyState(icon: Icons.category_outlined, message: l.noCategories)
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final c = list[i];
                final count = subs.where((s) => s.categoryId == c.id).length;
                return AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => CategoryEditScreen(category: c)),
                  ),
                  child: Opacity(
                    opacity: c.isActive ? 1 : 0.55,
                    child: Row(
                      children: [
                        CategoryAvatar(category: c),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.nameFor(context.lang),
                                style: context.tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                c.isActive ? l.subcategoryCount(count) : l.inactive,
                                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: c.isActive,
                          onChanged: (v) => ref.read(categoryRepoProvider).setCategoryActive(c.id, v),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
