import 'package:drift/drift.dart';

import 'app_database.dart';

class _SeedCategory {
  const _SeedCategory(this.type, this.en, this.ar, this.icon, this.color, [this.subs = const []]);

  final String type;
  final String en;
  final String ar;
  final String icon;
  final int color;
  final List<(String, String)> subs; // (english, arabic)
}

const List<_SeedCategory> _defaults = [
  // Expenses
  _SeedCategory('expense', 'Food', 'الطعام', 'restaurant', 0xFFF97316, [
    ('Groceries', 'مواد غذائية'),
    ('Restaurants', 'مطاعم'),
  ]),
  _SeedCategory('expense', 'Transportation', 'المواصلات', 'directions_car', 0xFF3B82F6, [
    ('Fuel', 'وقود'),
    ('Taxi', 'تاكسي'),
    ('Maintenance', 'صيانة'),
  ]),
  _SeedCategory('expense', 'Housing', 'السكن', 'home', 0xFF8B5CF6, [
    ('Rent', 'إيجار'),
  ]),
  _SeedCategory('expense', 'Bills', 'الفواتير', 'receipt_long', 0xFFEAB308, [
    ('Electricity & generator', 'كهرباء ومولدة'),
    ('Water', 'ماء'),
    ('Internet', 'إنترنت'),
    ('Mobile', 'هاتف'),
  ]),
  _SeedCategory('expense', 'Shopping', 'التسوق', 'shopping_bag', 0xFFEC4899),
  _SeedCategory('expense', 'Health', 'الصحة', 'local_hospital', 0xFFEF4444),
  _SeedCategory('expense', 'Education', 'التعليم', 'school', 0xFF06B6D4),
  _SeedCategory('expense', 'Entertainment', 'الترفيه', 'movie', 0xFFD946EF),
  _SeedCategory('expense', 'Family', 'العائلة', 'family_restroom', 0xFF14B8A6),
  _SeedCategory('expense', 'Other', 'أخرى', 'category', 0xFF64748B),
  // Income
  _SeedCategory('income', 'Salary', 'الراتب', 'payments', 0xFF22C55E),
  _SeedCategory('income', 'Business', 'الأعمال', 'storefront', 0xFF14B8A6),
  _SeedCategory('income', 'Freelance', 'عمل حر', 'laptop_mac', 0xFF3B82F6),
  _SeedCategory('income', 'Investments', 'الاستثمارات', 'trending_up', 0xFF84CC16),
  _SeedCategory('income', 'Gifts', 'الهدايا', 'card_giftcard', 0xFFEC4899),
  _SeedCategory('income', 'Other', 'أخرى', 'category', 0xFF64748B),
];

/// Inserts the default Iraqi-oriented category set (Arabic + English).
Future<void> seedDefaultCategories(AppDatabase db) async {
  for (final c in _defaults) {
    final id = await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            nameAr: c.ar,
            nameEn: c.en,
            type: c.type,
            icon: c.icon,
            color: c.color,
          ),
        );
    for (final s in c.subs) {
      await db.into(db.subcategories).insert(
            SubcategoriesCompanion.insert(categoryId: id, nameEn: s.$1, nameAr: s.$2),
          );
    }
  }
}
