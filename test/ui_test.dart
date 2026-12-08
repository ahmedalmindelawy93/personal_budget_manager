import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:personal_budget_manager/core/calculator.dart';
import 'package:personal_budget_manager/core/context_ext.dart';
import 'package:personal_budget_manager/core/enums.dart';
import 'package:personal_budget_manager/core/format.dart';
import 'package:personal_budget_manager/data/database/app_database.dart';
import 'package:personal_budget_manager/features/transactions/transaction_form_screen.dart';
import 'package:personal_budget_manager/l10n/app_localizations.dart';
import 'package:personal_budget_manager/providers/providers.dart';
import 'package:personal_budget_manager/theme/app_theme.dart';
import 'package:personal_budget_manager/widgets/amount_keypad.dart';
import 'package:personal_budget_manager/widgets/common.dart';

Widget host(Widget child, {String lang = 'en', ThemeMode mode = ThemeMode.light, List<Override> overrides = const []}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      locale: Locale(lang),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      home: child,
    ),
  );
}

final _created = DateTime(2026, 1, 1);
final _categories = [
  CategoryRow(id: 1, nameAr: 'الطعام', nameEn: 'Food', type: 'expense', icon: 'restaurant', color: 0xFFF97316, isActive: true, createdAt: _created),
  CategoryRow(id: 2, nameAr: 'الراتب', nameEn: 'Salary', type: 'income', icon: 'payments', color: 0xFF22C55E, isActive: true, createdAt: _created),
];
final _subs = [
  const SubcategoryRow(id: 1, categoryId: 1, nameAr: 'مواد غذائية', nameEn: 'Groceries', isActive: true),
];

List<Override> get dataOverrides => [
      categoriesProvider.overrideWith((ref) => Stream.value(_categories)),
      subcategoriesProvider.overrideWith((ref) => Stream.value(_subs)),
    ];

void main() {
  setUpAll(() async => initializeDateFormatting());

  group('Language and layout direction', () {
    testWidgets('Arabic is RTL with translated text and IQD in Arabic', (tester) async {
      await tester.pumpWidget(host(
        Builder(builder: (c) => Column(children: [Text(c.l.addExpense), AmountText(1250000)])),
        lang: 'ar',
      ));
      final ctx = tester.element(find.byType(Column));
      expect(Directionality.of(ctx), TextDirection.rtl);
      expect(find.text('إضافة مصروف'), findsOneWidget);
      expect(find.text('1,250,000 د.ع'), findsOneWidget);
    });

    testWidgets('English is LTR with translated text', (tester) async {
      await tester.pumpWidget(host(
        Builder(builder: (c) => Column(children: [Text(c.l.addExpense), AmountText(1250000)])),
      ));
      final ctx = tester.element(find.byType(Column));
      expect(Directionality.of(ctx), TextDirection.ltr);
      expect(find.text('Add expense'), findsOneWidget);
      expect(find.text('1,250,000 IQD'), findsOneWidget);
    });

    testWidgets('switching language updates the interface immediately', (tester) async {
      final lang = ValueNotifier('en');
      await tester.pumpWidget(ValueListenableBuilder<String>(
        valueListenable: lang,
        builder: (_, value, __) => host(Builder(builder: (c) => Text(c.l.settings)), lang: value),
      ));
      expect(find.text('Settings'), findsOneWidget);
      lang.value = 'ar';
      await tester.pumpAndSettle();
      expect(find.text('الإعدادات'), findsOneWidget);
      expect(Directionality.of(tester.element(find.byType(Text).first)), TextDirection.rtl);
    });

    testWidgets('every language provides the same strings for signed amounts', (tester) async {
      await tester.pumpWidget(host(
        Builder(builder: (c) => Text(Fmt.of(c).signed(-500))),
        lang: 'ar',
      ));
      expect(find.text('-500 د.ع'), findsOneWidget);
    });
  });

  group('Themes', () {
    testWidgets('light theme', (tester) async {
      await tester.pumpWidget(host(Builder(builder: (c) => Text('x', style: TextStyle(color: c.fin.income)))));
      final ctx = tester.element(find.text('x'));
      expect(Theme.of(ctx).brightness, Brightness.light);
      expect(ctx.fin.income, const Color(0xFF15803D));
      expect(ctx.fin.expense, const Color(0xFFDC2626));
    });

    testWidgets('dark theme', (tester) async {
      await tester.pumpWidget(host(const Text('x'), mode: ThemeMode.dark));
      final ctx = tester.element(find.text('x'));
      expect(Theme.of(ctx).brightness, Brightness.dark);
      expect(ctx.fin.income, const Color(0xFF4ADE80));
      expect(ctx.fin.expense, const Color(0xFFF87171));
      expect(Theme.of(ctx).colorScheme.surface, isNot(buildTheme(Brightness.light).colorScheme.surface));
    });

    testWidgets('positive amounts are green and negative amounts are red', (tester) async {
      await tester.pumpWidget(host(Column(children: const [AmountText(100), AmountText(-100)])));
      final texts = tester.widgetList<Text>(find.byType(Text)).toList();
      final ctx = tester.element(find.byType(Column));
      expect(texts[0].style!.color, ctx.fin.income);
      expect(texts[1].style!.color, ctx.fin.expense);
    });
  });

  group('Keypad', () {
    testWidgets('keypad drives the calculator and always stays left-to-right', (tester) async {
      var expr = '';
      await tester.pumpWidget(host(
        StatefulBuilder(builder: (context, setState) {
          return Column(children: [
            Text('expr:$expr'),
            Expanded(child: AmountKeypad(onKey: (k) => setState(() => expr = AmountCalculator.press(expr, k)))),
          ]);
        }),
        lang: 'ar',
      ));
      Future<void> tap(String k) async {
        await tester.tap(find.byKey(ValueKey('key_$k')));
        await tester.pump();
      }

      await tap('5');
      await tap('000');
      await tap('+');
      await tap('2');
      await tap('5');
      await tap('00');
      expect(find.text('expr:5000+2500'), findsOneWidget);
      await tap('=');
      expect(find.text('expr:7500'), findsOneWidget);
      await tap('⌫');
      expect(find.text('expr:750'), findsOneWidget);
      await tap('C');
      expect(find.text('expr:'), findsOneWidget);

      final keypadCtx = tester.element(find.byType(AmountKeypad));
      // The keypad wraps itself in an LTR Directionality even inside RTL screens.
      final dir = tester.widget<Directionality>(find.descendant(
        of: find.byType(AmountKeypad),
        matching: find.byType(Directionality),
      ).first);
      expect(dir.textDirection, TextDirection.ltr);
      expect(Directionality.of(keypadCtx), TextDirection.rtl);
    });
  });

  group('Transaction form', () {
    for (final lang in ['en', 'ar']) {
      testWidgets('quick entry flow ($lang)', (tester) async {
        await tester.binding.setSurfaceSize(const Size(420, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(host(
          const TransactionFormScreen(type: TxType.expense),
          lang: lang,
          overrides: dataOverrides,
        ));
        await tester.pumpAndSettle();

        final ctx = tester.element(find.byType(TransactionFormScreen));
        expect(Directionality.of(ctx), lang == 'ar' ? TextDirection.rtl : TextDirection.ltr);
        expect(find.text(ctx.l.addExpense), findsOneWidget); // title: type preselected
        expect(find.text(ctx.l.save), findsOneWidget);

        // Saving without an amount is blocked with a validation message.
        await tester.tap(find.byKey(const ValueKey('save_transaction')));
        await tester.pump();
        expect(find.text(ctx.l.errAmountInvalid), findsOneWidget);
        await tester.pumpAndSettle(const Duration(seconds: 5));

        // Typing an amount shows it formatted as IQD.
        await tester.tap(find.byKey(const ValueKey('key_5')));
        await tester.tap(find.byKey(const ValueKey('key_000')));
        await tester.pump();
        expect(find.text('5,000 ${ctx.l.currencyLabel}'), findsOneWidget);

        // Only expense categories are offered, and the subcategory appears after choosing one.
        expect(find.text(lang == 'ar' ? 'الطعام' : 'Food'), findsOneWidget);
        expect(find.text(lang == 'ar' ? 'الراتب' : 'Salary'), findsNothing);
        await tester.ensureVisible(find.text(lang == 'ar' ? 'الطعام' : 'Food'));
        await tester.tap(find.text(lang == 'ar' ? 'الطعام' : 'Food'));
        // The subcategory stream emits on the frame after the picker first subscribes.
        await tester.pumpAndSettle();
        expect(find.text(lang == 'ar' ? 'مواد غذائية' : 'Groceries'), findsOneWidget);
      });
    }

    testWidgets('income button preselects the income type', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(host(
        const TransactionFormScreen(type: TxType.income),
        overrides: dataOverrides,
      ));
      await tester.pumpAndSettle();
      expect(find.text('Add income'), findsOneWidget);
      expect(find.text('Salary'), findsOneWidget);
      expect(find.text('Food'), findsNothing);
    });
  });
}
