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
        _cell('Ingresos', totals.income, AppColors.incomeDeep),
        const SizedBox(width: 12),
        _cell('Gastos', totals.expense, AppColors.expenseDeep),
        const SizedBox(width: 12),
        _cell(
          'Neto',
          totals.net,
          totals.net >= 0 ? AppColors.incomeDeep : AppColors.expenseDeep,
        ),
      ],
    );
  }

  Widget _cell(String label, double value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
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
