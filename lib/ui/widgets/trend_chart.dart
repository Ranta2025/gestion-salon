import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_helpers.dart';
import '../../data/models/models.dart';

/// Monthly income vs. expense trend (two soft pastel lines).
class TrendChart extends StatelessWidget {
  final List<MonthPoint> points;
  final double height;

  const TrendChart({super.key, required this.points, this.height = 180});

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'Registrá movimientos para ver la tendencia',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.colors.textSecondary),
        ),
      );
    }

    final maxY = points
            .fold<double>(0, (m, p) => [m, p.income, p.expense].reduce(
                  (a, b) => a > b ? a : b,
                )) *
        1.2;

    LineChartBarData line(List<double> values, Color color) =>
        LineChartBarData(
          isCurved: true,
          curveSmoothness: 0.35,
          // Without this the curve dips below zero between months.
          preventCurveOverShooting: true,
          color: color,
          barWidth: 3,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(
            show: true,
            color: color.withValues(alpha: 0.12),
          ),
          spots: [
            for (var i = 0; i < values.length; i++)
              FlSpot(i.toDouble(), values[i]),
          ],
        );

    final chart = SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: maxY == 0 ? 10 : maxY,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                reservedSize: 26,
                getTitlesWidget: (value, meta) {
                  final i = value.toInt();
                  if (i < 0 || i >= points.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      DateHelpers.monthLabel(points[i].month)
                          .split(' ')
                          .first,
                      style: TextStyle(
                        fontSize: 10,
                        color: context.colors.textSecondary,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            line(points.map((p) => p.income).toList(), context.colors.incomeDeep),
            line(points.map((p) => p.expense).toList(), context.colors.expenseDeep),
          ],
        ),
      ),
    );

    return Column(
      children: [
        chart,
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _LegendDot(color: context.colors.incomeDeep, label: 'Ingresos'),
            SizedBox(width: 16),
            _LegendDot(color: context.colors.expenseDeep, label: 'Gastos'),
          ],
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: context.colors.textSecondary),
        ),
      ],
    );
  }
}
