import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../core/context_ext.dart';
import '../core/format.dart';
import '../core/stats.dart';

/// Grouped bars comparing income and expenses per time bucket.
/// The value axis always starts at zero so bar heights are honest.
class IncomeExpenseBarChart extends StatelessWidget {
  const IncomeExpenseBarChart({
    super.key,
    required this.buckets,
    required this.unit,
    this.weekdayLabels = false,
    this.showIncome = true,
    this.showExpense = true,
    this.height = 220,
  });

  final List<TimeBucket> buckets;
  final BucketUnit unit;
  final bool weekdayLabels;
  final bool showIncome;
  final bool showExpense;
  final double height;

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final fin = context.fin;
    final cs = context.cs;
    final n = buckets.length;

    var maxValue = 0;
    for (final b in buckets) {
      if (showIncome) maxValue = math.max(maxValue, b.income);
      if (showExpense) maxValue = math.max(maxValue, b.expense);
    }
    final maxY = maxValue == 0 ? 100.0 : maxValue * 1.15;
    final interval = maxY / 4;
    final labelStep = n > 12 ? (n / 6).ceil().toDouble() : 1.0;
    final rodWidth = n > 20 ? 3.0 : (n > 12 ? 5.0 : 9.0);
    final activeSeries = (showIncome ? 1 : 0) + (showExpense ? 1 : 0);

    final labelStyle = TextStyle(fontSize: 10, color: cs.onSurfaceVariant);

    return SizedBox(
      height: height,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: BarChart(
          BarChartData(
            maxY: maxY,
            minY: 0,
            alignment: BarChartAlignment.spaceAround,
            borderData: FlBorderData(show: false),
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: interval,
              getDrawingHorizontalLine: (_) =>
                  FlLine(color: cs.outlineVariant.withValues(alpha: 0.5), strokeWidth: 1),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 52,
                  interval: interval,
                  getTitlesWidget: (value, meta) {
                    if (value == meta.max) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(f.compact(value), style: labelStyle, textAlign: TextAlign.right),
                    );
                  },
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 26,
                  interval: labelStep,
                  getTitlesWidget: (value, meta) {
                    final i = value.toInt();
                    if (i < 0 || i >= n) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        f.bucketLabel(unit, buckets[i].start, weekdays: weekdayLabels),
                        style: labelStyle,
                      ),
                    );
                  },
                ),
              ),
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipItem: (group, groupIndex, rod, rodIndex) {
                  return BarTooltipItem(
                    f.money(rod.toY.round()),
                    const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                  );
                },
              ),
            ),
            barGroups: [
              for (var i = 0; i < n; i++)
                BarChartGroupData(
                  x: i,
                  barsSpace: activeSeries > 1 ? 3 : 0,
                  barRods: [
                    if (showIncome)
                      BarChartRodData(
                        toY: buckets[i].income.toDouble(),
                        color: fin.income,
                        width: rodWidth,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    if (showExpense)
                      BarChartRodData(
                        toY: buckets[i].expense.toDouble(),
                        color: fin.expense,
                        width: rodWidth,
                        borderRadius: BorderRadius.circular(3),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class PieSlice {
  const PieSlice({required this.label, required this.value, required this.color});

  final String label;
  final int value;
  final Color color;
}

/// Donut chart; the legend (with exact amounts and percentages) is rendered by the caller.
class DonutChart extends StatelessWidget {
  const DonutChart({super.key, required this.slices, this.size = 170, this.centerText});

  final List<PieSlice> slices;
  final double size;
  final String? centerText;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: size * 0.30,
              sections: [
                for (final s in slices)
                  PieChartSectionData(
                    value: s.value.toDouble(),
                    color: s.color,
                    radius: size * 0.18,
                    showTitle: false,
                  ),
              ],
            ),
          ),
          if (centerText != null)
            Padding(
              padding: EdgeInsets.all(size * 0.28),
              child: FittedBox(
                child: Text(
                  centerText!,
                  textDirection: TextDirection.ltr,
                  style: context.tt.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
