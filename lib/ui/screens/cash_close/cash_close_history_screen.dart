import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/repositories/finance_repository.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/ios_card.dart';

/// Read-only history of closed days, newest first.
class CashCloseHistoryScreen extends StatefulWidget {
  const CashCloseHistoryScreen({super.key});

  @override
  State<CashCloseHistoryScreen> createState() => _CashCloseHistoryScreenState();
}

class _CashCloseHistoryScreenState extends State<CashCloseHistoryScreen> {
  late Future<List<CashClose>> _closes = _load();

  Future<List<CashClose>> _load() =>
      context.read<FinanceRepository>().listCloses();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cierres de caja')),
      body: FutureBuilder<List<CashClose>>(
        future: _closes,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: EmptyState(
                icon: Icons.error_outline,
                message: 'No se pudieron leer los cierres',
                actionLabel: 'Reintentar',
                onAction: () => setState(() {
                  _closes = _load();
                }),
              ),
            );
          }
          final closes = snapshot.data;
          if (closes == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (closes.isEmpty) {
            return const Center(
              child: EmptyState(
                icon: Icons.lock_outline,
                message: 'Todavía no hay cierres.\n'
                    'Cerrá la caja del día desde Inicio.',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: closes.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, index) => _CloseCard(close: closes[index]),
          );
        },
      ),
    );
  }
}

class _CloseCard extends StatelessWidget {
  final CashClose close;

  const _CloseCard({required this.close});

  @override
  Widget build(BuildContext context) {
    final note = close.note;
    final secondary = TextStyle(fontSize: 12, color: context.colors.textSecondary);
    return IosCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  DateHelpers.humanDate(close.date),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                Formatters.money(close.net),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: close.net >= 0
                      ? context.colors.incomeDeep
                      : context.colors.expenseDeep,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Ingresos ${Formatters.money(close.totalIncome)} · '
            'Gastos ${Formatters.money(close.totalExpense)}',
            style: secondary,
          ),
          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('“$note”', style: secondary),
          ],
        ],
      ),
    );
  }
}
