import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';

/// Ingresos / Gastos / Neto side by side.
class TotalsRow extends StatelessWidget {
  final Totals totals;

  const TotalsRow({super.key, required this.totals});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _figure('Ingresos', totals.income, AppColors.incomeDeep),
        _figure('Gastos', totals.expense, AppColors.expenseDeep),
        _figure(
          'Neto',
          totals.net,
          totals.net >= 0 ? AppColors.incomeDeep : AppColors.expenseDeep,
        ),
      ],
    );
  }

  Widget _figure(String label, double value, Color color) {
    return Flexible(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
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
