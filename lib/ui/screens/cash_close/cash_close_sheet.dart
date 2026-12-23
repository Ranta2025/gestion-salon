import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../state/dashboard_controller.dart';
import '../../widgets/dialogs.dart';

/// Bottom sheet: shows today's summary and confirms the cash close.
Future<void> showCashCloseSheet(BuildContext context) async {
  final controller = context.read<DashboardController>();
  final totals = await controller.totalsForToday();
  if (!context.mounted) return;

  final close = await showModalBottomSheet<CashClose>(
    context: context,
    isScrollControlled: true,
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
      // Shown here: a snack bar would stay hidden behind the sheet.
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final totals = widget.totals;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Cierre de caja · Hoy',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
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
              ),
            ),
            if (_failed)
              Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'No se pudo cerrar la caja. Intentá de nuevo.',
                  style: TextStyle(color: context.colors.expenseDeep),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.lock_outline),
              label: Text(
                _busy
                    ? 'Cerrando…'
                    : widget.updating
                        ? 'Actualizar cierre'
                        : 'Confirmar cierre',
              ),
              onPressed: _busy ? null : _close,
            ),
          ],
        ),
      ),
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
