import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import 'stats.dart';

/// Converts Arabic-Indic / Persian digits to Western digits so numbers look
/// the same in every language and in the calculator keypad.
String toWesternDigits(String s) {
  const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    var i = arabicIndic.indexOf(ch);
    if (i < 0) i = persian.indexOf(ch);
    b.write(i >= 0 ? '$i' : ch);
  }
  return b.toString();
}

/// Locale-aware formatting for IQD amounts and dates.
class Fmt {
  const Fmt({
    required this.localeCode,
    required this.currency,
    this.thousand = 'K',
    this.million = 'M',
    this.billion = 'B',
  });

  factory Fmt.of(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Fmt(
      localeCode: Localizations.localeOf(context).languageCode,
      currency: l.currencyLabel,
      thousand: l.compactThousand,
      million: l.compactMillion,
      billion: l.compactBillion,
    );
  }

  final String localeCode;
  final String currency;
  final String thousand;
  final String million;
  final String billion;

  static final NumberFormat _int = NumberFormat('#,##0', 'en');

  /// 1,250,000
  String number(int v) => _int.format(v);

  /// 1,250,000 IQD
  String money(int v) => '${number(v)} $currency';

  /// +1,250,000 IQD / -500 IQD (zero has no sign)
  String signed(int v) {
    final sign = v > 0 ? '+' : (v < 0 ? '-' : '');
    return '$sign${number(v.abs())} $currency';
  }

  /// Short axis label: 1.5M, 250K ...
  String compact(num v) {
    final a = v.abs();
    final sign = v < 0 ? '-' : '';
    String fmt(double x, String suffix) {
      final s = x >= 100 || x == x.roundToDouble() ? x.round().toString() : x.toStringAsFixed(1);
      return '$sign$s $suffix';
    }

    if (a >= 1e9) return fmt(a / 1e9, billion);
    if (a >= 1e6) return fmt(a / 1e6, million);
    if (a >= 1e3) return fmt(a / 1e3, thousand);
    return '$sign${a.round()}';
  }

  String _d(DateFormat f, DateTime d) => toWesternDigits(f.format(d));

  String date(DateTime d) => _d(DateFormat.yMMMd(localeCode), d);
  String dateTime(DateTime d) => _d(DateFormat.yMMMd(localeCode).add_jm(), d);
  String time(DateTime d) => _d(DateFormat.jm(localeCode), d);
  String dayHeader(DateTime d) => _d(DateFormat.yMMMMEEEEd(localeCode), d);
  String monthYear(DateTime d) => _d(DateFormat.yMMMM(localeCode), d);
  String monthShort(DateTime d) => _d(DateFormat.MMM(localeCode), d);
  String weekdayShort(DateTime d) => _d(DateFormat.E(localeCode), d);
  String dayMonth(DateTime d) => _d(DateFormat.MMMd(localeCode), d);
  String year(DateTime d) => '${d.year}';

  /// Label for the x axis of a time-bucket chart.
  String bucketLabel(BucketUnit unit, DateTime start, {bool weekdays = false}) {
    switch (unit) {
      case BucketUnit.threeHours:
        return '${start.hour}:00';
      case BucketUnit.day:
        return weekdays ? weekdayShort(start) : '${start.day}';
      case BucketUnit.month:
        return monthShort(start);
      case BucketUnit.year:
        return year(start);
    }
  }
}
