/// A domain error carrying a stable [code] that the UI maps to a localized message.
class BudgetException implements Exception {
  const BudgetException(this.code);

  final String code;

  @override
  String toString() => 'BudgetException($code)';
}
