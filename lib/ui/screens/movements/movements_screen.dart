import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../state/movements_controller.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/ios_card.dart';
import '../../widgets/movement_filter_bar.dart';
import '../../widgets/movement_tile.dart';
import '../../widgets/paged_list_view.dart';
import '../../widgets/totals_row.dart';
import 'movement_form_screen.dart';

/// Full movements list, grouped by day, with type/date/category/employee
/// filters. The totals cover every matching movement, not only the listed ones.
class MovementsScreen extends StatelessWidget {
  const MovementsScreen({super.key});

  Future<bool> _confirmDelete(BuildContext context, Movement movement) =>
      confirmDialog(
        context,
        title: 'Eliminar movimiento',
        message: '¿Eliminar "${movement.categoryName ?? 'movimiento'}" '
            'de ${Formatters.money(movement.amount)}?',
        confirmLabel: 'Eliminar',
      );

  Future<void> _delete(
    BuildContext context,
    MovementsController controller,
    Movement movement,
  ) async {
    try {
      await controller.delete(movement.id!);
    } catch (_) {
      if (context.mounted) {
        showMessage(context, 'No se pudo eliminar. Intentá de nuevo.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<MovementsController>();
    final movements = controller.movements;

    return Column(
      children: [
        const SizedBox(height: 4),
        MovementFilterBar(
          filter: controller.filter,
          onChanged: controller.setFilter,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: IosCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: TotalsRow(totals: controller.summary.totals),
          ),
        ),
        Expanded(
          // Only the first load shows a spinner: replacing the list on every
          // change made it flicker and jump back to the top.
          child: movements.isEmpty
              ? Center(
                  child: controller.loading
                      ? const CircularProgressIndicator()
                      : const SingleChildScrollView(
                          child: EmptyState(
                            icon: Icons.receipt_long_outlined,
                            message: 'No hay movimientos para mostrar',
                          ),
                        ),
                )
              : RefreshIndicator(
                  onRefresh: controller.refresh,
                  child: PagedListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                    itemCount: movements.length,
                    hasMore: controller.hasMore,
                    onLoadMore: controller.loadMore,
                    itemBuilder: (context, index) {
                      final movement = movements[index];
                      final startsDay = index == 0 ||
                          !DateUtils.isSameDay(
                            movements[index - 1].date,
                            movement.date,
                          );
                      return Column(
                        key: ValueKey(movement.id),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (startsDay) DayHeader(date: movement.date),
                          _row(context, controller, movement),
                        ],
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    MovementsController controller,
    Movement movement,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey('movement-${movement.id}'),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: context.colors.expenseDeep,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(Icons.delete_outline, color: Colors.white),
        ),
        confirmDismiss: (_) => _confirmDelete(context, movement),
        onDismissed: (_) => _delete(context, controller, movement),
        child: IosCard(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => MovementFormScreen(editing: movement),
              fullscreenDialog: true,
            ),
          ),
          child: MovementTile(movement: movement, showDate: false),
        ),
      ),
    );
  }
}

/// "Hoy", "Ayer", "Vie 4 sep"… above the rows of that day.
class DayHeader extends StatelessWidget {
  final DateTime date;

  const DayHeader({super.key, required this.date});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      child: Text(
        DateHelpers.relativeDay(date),
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: context.colors.textSecondary,
        ),
      ),
    );
  }
}
