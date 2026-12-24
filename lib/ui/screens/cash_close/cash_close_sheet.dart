import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../state/dashboard_controller.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/form_sheet.dart';

/// Bottom sheet: shows today's summary and confirms the cash close.
Future<void> showCashCloseSheet(BuildContext context) async {
  final controller = context.read<DashboardController>();
  final totals = await controller.totalsForToday();
  if (!context.mounted) return;

  final close = await showFormSheet<CashClose>(
    context,
    builder: (_) => _CashCloseSheet(
      totals: totals,
      previousNote: controller.todayClose?.note,
      updating: controller.todayClosed,
    ),
  );
  if (close != null && context.mounted) {
    showMessage(context, 'Caja cerrada: ${Formatters.money(close.net)} netos');
  }
}

class _CashCloseSheet extends StatefulWidget {
  final Totals totals;

  /// Closing again replaces the stored close, so its note starts filled in.
  final String? previousNote;
  final bool updating;

  const _CashCloseSheet({
    required this.totals,
    required this.previousNote,
    required this.updating,
  });

  @override
  State<_CashCloseSheet> createState() => _CashCloseSheetState();
}

class _CashCloseSheetState extends State<_CashCloseSheet> {
  late final _note = TextEditingController(text: widget.previousNote);
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final note = _note.text.trim();
    try {
      final close = await context
          .read<DashboardController>()
          .closeToday(note: note.isEmpty ? null : note);
      if (mounted) Navigator.pop(context, close);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final totals = widget.totals;
    return FormSheet(
      title: 'Cierre de caja · Hoy',
      saveIcon: Icons.lock_outline,
      saveLabel: widget.updating ? 'Actualizar cierre' : 'Confirmar cierre',
      savingLabel: 'Cerrando…',
      saving: _busy,
      error: _failed ? 'No se pudo cerrar la caja. Intentá de nuevo.' : null,
      onSave: _close,
      children: [
        _SummaryRow(
          label: 'Ingresos',
          value: totals.income,
          color: context.colors.incomeDeep,
        ),
        _SummaryRow(
          label: 'Gastos',
          value: totals.expense,
          color: context.colors.expenseDeep,
        ),
        const Divider(height: 24),
        _SummaryRow(
          label: 'Balance neto',
          value: totals.net,
          color: totals.net >= 0
              ? context.colors.incomeDeep
              : context.colors.expenseDeep,
          emphasized: true,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nota del cierre (opcional)',
            prefixIcon: Icon(Icons.notes),
          ),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  final bool emphasized;

  const _SummaryRow({
    required this.label,
    required this.value,
    required this.color,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: emphasized ? 16 : 14,
                fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            Formatters.money(value),
            style: TextStyle(
              fontSize: emphasized ? 20 : 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
