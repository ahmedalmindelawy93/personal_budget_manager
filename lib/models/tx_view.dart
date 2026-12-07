import '../core/enums.dart';
import '../core/dates.dart';
import '../data/database/app_database.dart';

extension CategoryRowX on CategoryRow {
  String nameFor(String lang) => lang == 'ar' ? nameAr : nameEn;
  TxType get txType => TxType.parse(type);
}

extension SubcategoryRowX on SubcategoryRow {
  String nameFor(String lang) => lang == 'ar' ? nameAr : nameEn;
}

extension TransactionRowX on TransactionRow {
  TxType get txType => TxType.parse(type);
  bool get isIncome => type == TxType.income.name;
}

/// A transaction joined with its category / subcategory for display.
class TxView {
  const TxView(this.tx, this.category, this.subcategory);

  final TransactionRow tx;
  final CategoryRow category;
  final SubcategoryRow? subcategory;

  bool get isIncome => tx.isIncome;
  int get signedAmount => isIncome ? tx.amount : -tx.amount;
}

List<TxView> buildViews(
  Iterable<TransactionRow> txs,
  Map<int, CategoryRow> categories,
  Map<int, SubcategoryRow> subcategories,
) {
  final out = <TxView>[];
  for (final t in txs) {
    final c = categories[t.categoryId];
    if (c == null) continue;
    final sid = t.subcategoryId;
    out.add(TxView(t, c, sid == null ? null : subcategories[sid]));
  }
  return out;
}

const Object _unset = Object();

/// Filter used by the transactions list and the statistics section.
class TxFilter {
  const TxFilter({this.type, this.categoryId, this.subcategoryId, this.span, this.query = ''});

  final TxType? type;
  final int? categoryId;
  final int? subcategoryId;
  final DateSpan? span;
  final String query;

  bool get isEmpty =>
      type == null && categoryId == null && subcategoryId == null && span == null && query.trim().isEmpty;

  TxFilter copyWith({
    Object? type = _unset,
    Object? categoryId = _unset,
    Object? subcategoryId = _unset,
    Object? span = _unset,
    String? query,
  }) {
    return TxFilter(
      type: identical(type, _unset) ? this.type : type as TxType?,
      categoryId: identical(categoryId, _unset) ? this.categoryId : categoryId as int?,
      subcategoryId: identical(subcategoryId, _unset) ? this.subcategoryId : subcategoryId as int?,
      span: identical(span, _unset) ? this.span : span as DateSpan?,
      query: query ?? this.query,
    );
  }
}

List<TxView> applyFilter(Iterable<TxView> views, TxFilter f) {
  final q = f.query.trim().toLowerCase();
  final qDigits = q.replaceAll(RegExp(r'[^0-9]'), '');
  return [
    for (final v in views)
      if (_matches(v, f, q, qDigits)) v,
  ];
}

bool _matches(TxView v, TxFilter f, String q, String qDigits) {
  final t = v.tx;
  if (f.type != null && t.type != f.type!.name) return false;
  if (f.categoryId != null && t.categoryId != f.categoryId) return false;
  if (f.subcategoryId != null && t.subcategoryId != f.subcategoryId) return false;
  if (f.span != null && !f.span!.contains(t.transactionDate)) return false;
  if (q.isEmpty) return true;
  final haystack = [
    t.notes ?? '',
    v.category.nameAr,
    v.category.nameEn,
    v.subcategory?.nameAr ?? '',
    v.subcategory?.nameEn ?? '',
  ].join(' ').toLowerCase();
  if (haystack.contains(q)) return true;
  if (qDigits.isNotEmpty && t.amount.toString().contains(qDigits)) return true;
  return false;
}
