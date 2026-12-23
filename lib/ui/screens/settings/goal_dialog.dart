import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/date_helpers.dart';
import '../../../state/dashboard_controller.dart';
import '../../widgets/dialogs.dart';

/// Asks for the current month's income goal and saves it.
Future<void> editMonthlyGoal(BuildContext context) async {
  final controller = context.read<DashboardController>();
  final month = DateHelpers.monthLabel(DateHelpers.monthKey(DateTime.now()));
  final amount = await showAmountDialog(
    context,
    title: 'Meta de ingresos · $month',
    label: 'Objetivo del mes',
    initial: controller.goal?.amount,
  );
  if (amount == null) return;
  try {
    await controller.setGoal(amount);
  } catch (_) {
    if (context.mounted) {
      showMessage(context, 'No se pudo guardar la meta. Intentá de nuevo.');
    }
  }
}
