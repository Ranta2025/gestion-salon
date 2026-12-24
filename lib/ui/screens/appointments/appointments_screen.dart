import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/utils/reminder_rules.dart';
import '../../../data/models/models.dart';
import '../../../state/appointments_controller.dart';
import '../../../state/movements_controller.dart';
import '../../../state/whatsapp_controller.dart';
import '../../widgets/action_tile.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/ios_card.dart';
import '../../widgets/notice_banner.dart';
import '../../widgets/paged_list_view.dart';
import '../../widgets/segmented_choice.dart';
import '../movements/movements_screen.dart' show DayHeader;
import '../settings/whatsapp_screen.dart';
import 'appointment_form_screen.dart';

enum _AppointmentAction { complete, remind, edit, cancel, delete }

/// Appointments in two lists: the ones still to attend (oldest first, so an
/// overdue one is never buried) and the finished ones (newest first). Tapping
/// a row opens the actions its status allows; charging has its own button.
class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key});

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  bool _showPast = false;

  Future<void> _openActions(Appointment appointment) async {
    final scheduled = appointment.status == AppointmentStatus.scheduled;
    final action = await showModalBottomSheet<_AppointmentAction>(
      context: context,
      // As tall as it needs, and it scrolls on short screens.
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        Widget tile(
          _AppointmentAction action,
          IconData icon,
          String label,
          Color color,
        ) =>
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ActionTile(
                icon: icon,
                label: label,
                color: color,
                onTap: () => Navigator.pop(sheetContext, action),
              ),
            );

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  appointment.clientName ?? 'Cliente eliminado',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                if (scheduled) ...[
                  tile(
                    _AppointmentAction.complete,
                    Icons.check_circle_outline,
                    'Cobrar y marcar como realizada',
                    context.colors.incomeDeep,
                  ),
                  if (cubanDigits(appointment.clientPhone) != null)
                    tile(
                      _AppointmentAction.remind,
                      Icons.chat_outlined,
                      'Escribirle por WhatsApp',
                      sheetContext.colors.accentDeep,
                    ),
                  tile(
                    _AppointmentAction.edit,
                    Icons.edit_outlined,
                    'Editar cita',
                    context.colors.accentDeep,
                  ),
                  tile(
                    _AppointmentAction.cancel,
                    Icons.event_busy_outlined,
                    'Cancelar cita',
                    context.colors.expenseDeep,
                  ),
                ],
                tile(
                  _AppointmentAction.delete,
                  Icons.delete_outline,
                  'Eliminar',
                  context.colors.textSecondary,
                ),
              ],
            ),
          ),
        );
      },
    );
    if (action == null || !mounted) return;

    switch (action) {
      case _AppointmentAction.complete:
        await _charge(appointment);
      case _AppointmentAction.remind:
        final opened =
            await context.read<WhatsAppController>().openChat(appointment);
        if (!opened && mounted) {
          showMessage(context, 'No se encontró WhatsApp en este teléfono.');
        }
      case _AppointmentAction.edit:
        await Navigator.of(context).push(
          MaterialPageRoute<bool>(
            builder: (_) => AppointmentFormScreen(editing: appointment),
            fullscreenDialog: true,
          ),
        );
      case _AppointmentAction.cancel:
        await _confirmAndRun(
          title: 'Cancelar cita',
          question: '¿Cancelar la cita de',
          confirmLabel: 'Cancelar cita',
          appointment: appointment,
          action: (controller) => controller.cancel(appointment.id!),
        );
      case _AppointmentAction.delete:
        await _confirmAndRun(
          title: 'Eliminar cita',
          question: '¿Eliminar definitivamente la cita de',
          confirmLabel: 'Eliminar',
          appointment: appointment,
          action: (controller) => controller.delete(appointment.id!),
        );
    }
  }

  Future<void> _confirmAndRun({
    required String title,
    required String question,
    required String confirmLabel,
    required Appointment appointment,
    required Future<void> Function(AppointmentsController) action,
  }) async {
    final controller = context.read<AppointmentsController>();
    final confirmed = await confirmDialog(
      context,
      title: title,
      message: '$question "${appointment.clientName ?? 'este cliente'}"?',
      confirmLabel: confirmLabel,
    );
    if (!confirmed) return;
    try {
      await action(controller);
    } catch (_) {
      if (mounted) {
        showMessage(context, 'No se pudo guardar. Intentá de nuevo.');
      }
    }
  }

  /// The charged amount becomes an income `Movement`
  /// (see `AppointmentsController.complete`).
  Future<void> _charge(Appointment appointment) async {
    final controller = context.read<AppointmentsController>();
    final movements = context.read<MovementsController>();
    final amount = await showAmountSheet(
      context,
      title: '¿Cuánto cobraste?',
      label: 'Monto cobrado',
      saveLabel: 'Registrar cobro',
    );
    if (amount == null) return;
    try {
      await controller.complete(appointment.id!, amountCharged: amount);
    } catch (_) {
      if (mounted) {
        showMessage(
          context,
          'No se pudo registrar el cobro. Intentá de nuevo.',
        );
      }
      return;
    }
    // complete() writes the income straight through the repository.
    await movements.refresh();
    if (mounted) showMessage(context, 'Cobro registrado en Movimientos');
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppointmentsController>();
    final whatsApp = context.watch<WhatsAppController>();
    final pending = controller.pending;
    final list = _showPast ? controller.history : pending;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SegmentedChoice(
            options: {
              false: 'Pendientes (${pending.length})',
              true: 'Historial',
            },
            selected: _showPast,
            onChanged: (value) => setState(() => _showPast = value),
          ),
        ),
        if (whatsApp.dropped)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: NoticeBanner(
              icon: Icons.link_off,
              text: 'WhatsApp se desvinculó y los recordatorios no salen.',
              actionLabel: 'Arreglar',
              onAction: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const WhatsAppScreen()),
              ),
            ),
          ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: controller.loading
                      ? const CircularProgressIndicator()
                      : EmptyState(
                          icon: Icons.event_note_outlined,
                          message: _showPast
                              ? 'Acá vas a ver las citas realizadas '
                                  'y canceladas'
                              : 'No hay citas pendientes.\n'
                                  'Tocá "+" para agendar una.',
                        ),
                )
              : PagedListView(
                  key: PageStorageKey('appointments-$_showPast'),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                  itemCount: list.length,
                  hasMore: _showPast && controller.hasMoreHistory,
                  onLoadMore: controller.loadMoreHistory,
                  itemBuilder: (context, index) {
                    final appointment = list[index];
                    final startsDay = index == 0 ||
                        !DateUtils.isSameDay(
                          list[index - 1].dateTime,
                          appointment.dateTime,
                        );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (startsDay) DayHeader(date: appointment.dateTime),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _AppointmentCard(
                            appointment: appointment,
                            reminder: whatsApp.stateOf(appointment),
                            onTap: () => _openActions(appointment),
                            onCharge: () => _charge(appointment),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// What happened, or will happen, with the WhatsApp message.
class _ReminderLine extends StatelessWidget {
  final ReminderState state;
  final DateTime dateTime;

  const _ReminderLine({required this.state, required this.dateTime});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final time = reminderTimeFor(dateTime);
    final (icon, text, color) = switch (state) {
      ReminderState.sent =>
        (Icons.done_all, 'Recordatorio enviado', colors.incomeDeep),
      ReminderState.scheduled => (
          Icons.schedule,
          'Recordatorio: ${DateHelpers.relativeDay(time)} '
              '${DateHelpers.humanTime(time)}',
          colors.textSecondary,
        ),
      ReminderState.queued => (
          Icons.cloud_queue,
          'Recordatorio en espera de conexión',
          colors.goalDeep,
        ),
      ReminderState.skipped => (
          Icons.notifications_off_outlined,
          'Sin recordatorio: faltaban menos de dos días',
          colors.textSecondary,
        ),
      ReminderState.noPhone => (
          Icons.phone_disabled_outlined,
          'Sin recordatorio: falta el teléfono',
          colors.goalDeep,
        ),
      ReminderState.noWhatsApp => (
          Icons.error_outline,
          'Ese número no tiene WhatsApp',
          colors.expenseDeep,
        ),
      ReminderState.failed => (
          Icons.error_outline,
          'WhatsApp no aceptó el recordatorio',
          colors.expenseDeep,
        ),
      ReminderState.none => (Icons.remove, '', colors.textSecondary),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 12, color: color)),
          ),
        ],
      ),
    );
  }
}

class _AppointmentCard extends StatelessWidget {
  final Appointment appointment;
  final ReminderState reminder;
  final VoidCallback onTap;
  final VoidCallback onCharge;

  const _AppointmentCard({
    required this.appointment,
    required this.reminder,
    required this.onTap,
    required this.onCharge,
  });

  @override
  Widget build(BuildContext context) {
    final description = appointment.description;
    final overdue = appointment.status == AppointmentStatus.scheduled &&
        appointment.dateTime.isBefore(DateTime.now());

    return IosCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          Text(
            DateHelpers.humanTime(appointment.dateTime),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: context.colors.accentDeep,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appointment.clientName ?? 'Cliente eliminado',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (description != null && description.isNotEmpty)
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: context.colors.textSecondary,
                    ),
                  ),
                if (!overdue &&
                    appointment.status == AppointmentStatus.scheduled &&
                    reminder != ReminderState.none)
                  _ReminderLine(
                    state: reminder,
                    dateTime: appointment.dateTime,
                  ),
                if (overdue)
                  Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'Ya pasó: cobrala o cancelala',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.colors.expenseDeep,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          switch (appointment.status) {
            AppointmentStatus.scheduled =>
              TextButton(onPressed: onCharge, child: const Text('Cobrar')),
            AppointmentStatus.completed => _StatusBadge(
                label: 'Realizada',
                color: context.colors.incomeDeep,
              ),
            AppointmentStatus.cancelled => _StatusBadge(
                label: 'Cancelada',
                color: context.colors.expenseDeep,
              ),
          },
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
