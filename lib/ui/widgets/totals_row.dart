import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';

/// Income, expenses and net side by side. Large amounts shrink to fit.
class TotalsRow extends StatelessWidget {
  final Totals totals;

  const TotalsRow({super.key, required this.totals});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _cell(context, 'Ingresos', totals.income, context.colors.incomeDeep),
        const SizedBox(width: 12),
        _cell(context, 'Gastos', totals.expense, context.colors.expenseDeep),
        const SizedBox(width: 12),
        _cell(
          context,
          'Neto',
          totals.net,
          totals.net >= 0 ? context.colors.incomeDeep : context.colors.expenseDeep,
        ),
      ],
    );
  }

  Widget _cell(
    BuildContext context,
    String label,
    double value,
    Color color,
  ) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: context.colors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              Formatters.money(value),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
