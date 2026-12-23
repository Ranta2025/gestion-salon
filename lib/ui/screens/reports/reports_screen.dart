import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/repositories/finance_repository.dart';
import '../../../data/repositories/movement_repository.dart';
import '../../../services/export_service.dart';
import '../../../state/movements_controller.dart';
import '../../widgets/chart_capture.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/income_expense_pie.dart';
import '../../widgets/ios_card.dart';
import '../../widgets/movement_filter_bar.dart';
import '../../widgets/section_title.dart';
import '../../widgets/totals_row.dart';
import '../../widgets/trend_chart.dart';

/// Filterable report with PDF/CSV export. Charts are wrapped in
/// [RepaintBoundary] so the PDF embeds exactly what the user sees.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  static const int _previewRows = 50;

  final _pieKey = GlobalKey();
  final _trendKey = GlobalKey();
  final _exporter = ExportService();
  late final MovementsController _source;

  MovementFilter _filter = MovementFilter(range: DateHelpers.currentMonth());

  List<Movement> _movements = const [];
  List<MonthPoint> _trend = const [];
  Totals _totals = Totals.zero;
  bool _loading = true;
  bool _failed = false;
  bool _exporting = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _source = context.read<MovementsController>();
    // This tab stays alive: without this, movements added after opening it
    // were missing from the report and from the exported files.
    _source.revision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _source.revision.removeListener(_load);
    super.dispose();
  }

  String get _periodLabel => DateHelpers.rangeLabel(_filter.range!);

  void _setFilter(MovementFilter filter) {
    _filter = filter;
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _loading = true);
    final movementsRepo = context.read<MovementRepository>();
    final financeRepo = context.read<FinanceRepository>();
    try {
      final results = await Future.wait([
        movementsRepo.query(filter: _filter),
        movementsRepo.summary(_filter),
        financeRepo.monthlyTrend(6),
      ]);
      // A newer filter was chosen meanwhile.
      if (!mounted || request != _request) return;
      setState(() {
        _movements = results[0] as List<Movement>;
        _totals = (results[1] as MovementSummary).totals;
        _trend = results[2] as List<MonthPoint>;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _exportPdf() async {
    setState(() => _exporting = true);
    try {
      // Let charts settle into the repaint boundaries before capturing.
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final piePng = await captureBoundaryPng(_pieKey);
      final trendPng = await captureBoundaryPng(_trendKey);
      await _exporter.sharePdf(
        periodLabel: _periodLabel,
        totals: _totals,
        movements: _movements,
        piePng: piePng,
        trendPng: trendPng,
      );
    } catch (_) {
      if (mounted) {
        showMessage(context, 'No se pudo exportar. Intentá de nuevo.');
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportCsv() async {
    setState(() => _exporting = true);
    try {
      await _exporter.shareCsv(
        movements: _movements,
        periodLabel: _periodLabel,
      );
    } catch (_) {
      if (mounted) {
        showMessage(context, 'No se pudo exportar. Intentá de nuevo.');
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canExport = !_exporting && !_loading && _movements.isNotEmpty;

    // A Column and not a lazy list: the charts have to stay mounted to be
    // captured for the PDF, wherever the user scrolled to.
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MovementFilterBar(
            filter: _filter,
            rangeRequired: true,
            onChanged: _setFilter,
          ),
          // Keeps its height, so the content doesn't jump on every change.
          SizedBox(
            height: 8,
            child: _loading
                ? const Center(child: LinearProgressIndicator(minHeight: 2))
                : null,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IosCard(
                  child: Column(
                    children: [
                      Text(
                        _periodLabel,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: context.colors.textSecondary,
                        ),
                      ),
                      RepaintBoundary(
                        key: _pieKey,
                        child: Container(
                          color: context.colors.card,
                          padding: const EdgeInsets.all(8),
                          child: IncomeExpensePie(
                            income: _totals.income,
                            expense: _totals.expense,
                            size: 170,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TotalsRow(totals: _totals),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('PDF'),
                        onPressed: canExport ? _exportPdf : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.table_chart_outlined),
                        label: const Text('Excel (CSV)'),
                        onPressed: canExport ? _exportCsv : null,
                      ),
                    ),
                  ],
                ),
                if (_exporting)
                  Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'Preparando el archivo…',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.colors.textSecondary),
                    ),
                  ),
                const SizedBox(height: 12),
                IosCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionTitle('Últimos 6 meses'),
                      const SizedBox(height: 12),
                      RepaintBoundary(
                        key: _trendKey,
                        child: Container(
                          color: context.colors.card,
                          child: TrendChart(points: _trend),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SectionTitle('Movimientos (${_movements.length})'),
                const SizedBox(height: 8),
                _movementsCard(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _movementsCard() {
    if (_failed) {
      return EmptyState(
        icon: Icons.error_outline,
        message: 'No se pudo armar el reporte',
        actionLabel: 'Reintentar',
        onAction: _load,
      );
    }
    if (_movements.isEmpty) {
      return _loading
          ? const SizedBox(height: 120)
          : const EmptyState(
              icon: Icons.bar_chart_outlined,
              message: 'No hay movimientos en este período',
            );
    }
    return IosCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          for (final movement in _movements.take(_previewRows))
            _ReportRow(movement: movement),
          if (_movements.length > _previewRows)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'Mostrando $_previewRows de ${_movements.length}. '
                'El PDF y el CSV incluyen todos.',
                style: TextStyle(
                  fontSize: 12,
                  color: context.colors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  final Movement movement;

  const _ReportRow({required this.movement});

  @override
  Widget build(BuildContext context) {
    final color =
        movement.isIncome ? context.colors.incomeDeep : context.colors.expenseDeep;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              '${DateHelpers.humanShort(movement.date)} '
              '${DateHelpers.humanTime(movement.date)}',
              style: TextStyle(
                fontSize: 12,
                color: context.colors.textSecondary,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              movement.categoryName ?? movement.type.labelEs,
              style: const TextStyle(fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            Formatters.money(movement.amount),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
