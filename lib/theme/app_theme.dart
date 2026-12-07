import 'package:flutter/material.dart';

/// Semantic colors: green = positive / income, red = negative / expense.
@immutable
class FinanceColors extends ThemeExtension<FinanceColors> {
  const FinanceColors({
    required this.income,
    required this.expense,
    required this.incomeContainer,
    required this.expenseContainer,
    required this.incomeStrong,
    required this.expenseStrong,
  });

  final Color income;
  final Color expense;
  final Color incomeContainer;
  final Color expenseContainer;

  /// Saturated variants with good contrast against white text (filled buttons).
  final Color incomeStrong;
  final Color expenseStrong;

  @override
  FinanceColors copyWith({
    Color? income,
    Color? expense,
    Color? incomeContainer,
    Color? expenseContainer,
    Color? incomeStrong,
    Color? expenseStrong,
  }) {
    return FinanceColors(
      income: income ?? this.income,
      expense: expense ?? this.expense,
      incomeContainer: incomeContainer ?? this.incomeContainer,
      expenseContainer: expenseContainer ?? this.expenseContainer,
      incomeStrong: incomeStrong ?? this.incomeStrong,
      expenseStrong: expenseStrong ?? this.expenseStrong,
    );
  }

  @override
  FinanceColors lerp(ThemeExtension<FinanceColors>? other, double t) {
    if (other is! FinanceColors) return this;
    return FinanceColors(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      incomeContainer: Color.lerp(incomeContainer, other.incomeContainer, t)!,
      expenseContainer: Color.lerp(expenseContainer, other.expenseContainer, t)!,
      incomeStrong: Color.lerp(incomeStrong, other.incomeStrong, t)!,
      expenseStrong: Color.lerp(expenseStrong, other.expenseStrong, t)!,
    );
  }
}

const _lightFinance = FinanceColors(
  income: Color(0xFF15803D),
  expense: Color(0xFFDC2626),
  incomeContainer: Color(0xFFDCFCE7),
  expenseContainer: Color(0xFFFEE2E2),
  incomeStrong: Color(0xFF15803D),
  expenseStrong: Color(0xFFB91C1C),
);

const _darkFinance = FinanceColors(
  income: Color(0xFF4ADE80),
  expense: Color(0xFFF87171),
  incomeContainer: Color(0xFF14352A),
  expenseContainer: Color(0xFF3F1D1D),
  incomeStrong: Color(0xFF15803D),
  expenseStrong: Color(0xFFB91C1C),
);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF0F766E),
    brightness: brightness,
  );
  final fin = brightness == Brightness.dark ? _darkFinance : _lightFinance;

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    extensions: [fin],
    visualDensity: VisualDensity.standard,
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      indicatorColor: scheme.primaryContainer,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
