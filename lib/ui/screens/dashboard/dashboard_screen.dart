import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../data/models/models.dart';
import '../../../state/appointments_controller.dart';
import '../../../state/dashboard_controller.dart';
import '../../widgets/client_avatar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/expense_category_pie.dart';
import '../../widgets/goal_progress.dart';
import '../../widgets/income_expense_pie.dart';
import '../../widgets/ios_card.dart';
import '../../widgets/movement_tile.dart';
import '../../widgets/section_title.dart';
import '../../widgets/segmented_choice.dart';
import '../../widgets/totals_row.dart';
import '../../widgets/trend_chart.dart';
import '../cash_close/cash_close_history_screen.dart';
import '../cash_close/cash_close_sheet.dart';
import '../home_shell.dart';
import '../movements/movement_form_screen.dart';
import '../settings/monthly_goal.dart';

/// What the owner checks and does every day goes first; the charts that are
/// read once in a while go last.
class DashboardScreen extends StatelessWidget {
  final ValueChanged<HomeTab> onOpenTab;

  const DashboardScreen({super.key, required this.onOpenTab});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DashboardController>();
    final next = context.watch<AppointmentsController>().upcoming.firstOrNull;

    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          SegmentedChoice(
            options: {
              for (final period in DashPeriod.values) period: period.label,
            },
            selected: controller.period,
            onChanged: controller.setPeriod,
          ),
          const SizedBox(height: 16),
          IosCard(
            child: Column(
              children: [
                IncomeExpensePie(
                  income: controller.totals.income,
                  expense: controller.totals.expense,
                  size: 190,
                ),
                const SizedBox(height: 16),
                TotalsRow(totals: controller.totals),
              ],
            ),
          ),
          if (next != null) ...[
            const SizedBox(height: 12),
            _NextAppointment(
              appointment: next,
              onTap: () => onOpenTab(HomeTab.appointments),
            ),
          ],
          const SizedBox(height: 12),
          _CashCloseCard(close: controller.todayClose),
          const SizedBox(height: 12),
          IosCard(
            child: GoalProgress(
              current: controller.monthIncome,
              goal: controller.goal?.amount,
              onSetGoal: () => editMonthlyGoal(context),
            ),
          ),
          const SizedBox(height: 12),
          IosCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionTitle(
                  'Últimos movimientos',
                  trailing: controller.lastMovements.isEmpty
                      ? null
                      : TextButton(
                          onPressed: () => onOpenTab(HomeTab.movements),
                          child: const Text('Ver todos'),
                        ),
                ),
                if (controller.lastMovements.isEmpty)
                  const Center(
                    child: EmptyState(
                      icon: Icons.receipt_long_outlined,
                      message: 'Todavía no hay movimientos.\n'
                          'Tocá "+" para registrar el primero.',
                    ),
                  )
                else
                  for (final movement in controller.lastMovements)
                    MovementTile(
                      movement: movement,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => MovementFormScreen(editing: movement),
                          fullscreenDialog: true,
                        ),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          IosCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Tendencia mensual'),
                const SizedBox(height: 12),
                TrendChart(points: controller.trend),
              ],
            ),
          ),
          const SizedBox(height: 12),
          IosCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Gastos por categoría'),
                const SizedBox(height: 12),
                Center(
                  child: ExpenseCategoryPie(slices: controller.expenseSlices),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NextAppointment extends StatelessWidget {
  final Appointment appointment;
  final VoidCallback onTap;

  const _NextAppointment({required this.appointment, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = appointment.clientName ?? 'Cliente eliminado';
    return IosCard(
      onTap: onTap,
      child: Row(
        children: [
          ClientAvatar(name: name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Próxima cita',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.colors.textSecondary,
                  ),
                ),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                DateHelpers.humanTime(appointment.dateTime),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: context.colors.accentDeep,
                ),
              ),
              Text(
                DateHelpers.relativeDay(appointment.dateTime),
                style: TextStyle(
                  fontSize: 12,
                  color: context.colors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CashCloseCard extends StatelessWidget {
  final CashClose? close;

  const _CashCloseCard({required this.close});

  @override
  Widget build(BuildContext context) {
    final close = this.close;
    return IosCard(
      onTap: () => showCashCloseSheet(context),
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: context.colors.goal.withValues(alpha: 0.2),
            child: Icon(
              close == null ? Icons.lock_open_outlined : Icons.lock_outline,
              color: context.colors.goalDeep,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  close == null ? 'Cerrar la caja de hoy' : 'Caja cerrada',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  close == null
                      ? 'Todavía está abierta'
                      : 'A las ${DateHelpers.humanTime(close.closedAt)} · '
                          'tocá para actualizar',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Historial de cierres',
            icon: Icon(Icons.history, color: context.colors.textSecondary),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CashCloseHistoryScreen(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
