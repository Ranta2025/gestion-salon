import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_helpers.dart';
import '../../data/models/models.dart';
import '../../data/repositories/movement_repository.dart';
import '../../state/catalog_controller.dart';
import '../../state/dashboard_controller.dart' show DashPeriod;
import '../../state/movements_controller.dart';

/// Date, type, category and employee filters in one scrolling row, shared by
/// Movimientos and Reportes. Every choice applies right away.
class MovementFilterBar extends StatelessWidget {
  final MovementFilter filter;
  final ValueChanged<MovementFilter> onChanged;

  /// Reports always cover a period, so there the dates cannot be cleared.
  final bool rangeRequired;

  const MovementFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
    this.rangeRequired = false,
  });

  static bool _sameDays(DateTimeRange a, DateTimeRange b) =>
      DateHelpers.dayKey(a.start) == DateHelpers.dayKey(b.start) &&
      DateHelpers.dayKey(a.end) == DateHelpers.dayKey(b.end);

  static String _presetLabel(DashPeriod period) => switch (period) {
        DashPeriod.day => 'Hoy',
        DashPeriod.week => 'Esta semana',
        DashPeriod.month => 'Este mes',
        DashPeriod.year => 'Este año',
      };

  String get _rangeLabel {
    final range = filter.range;
    if (range == null) return 'Fechas';
    for (final period in DashPeriod.values) {
      if (_sameDays(period.range(), range)) return _presetLabel(period);
    }
    return DateHelpers.rangeLabel(range);
  }

  void _setRange(DateTimeRange? range) => onChanged(
        MovementFilter(
          range: range,
          type: filter.type,
          serviceId: filter.serviceId,
          expenseCategoryId: filter.expenseCategoryId,
          employee: filter.employee,
        ),
      );

  /// Services belong to income and categories to expenses: changing the type
  /// drops both.
  void _setType(MovementType? type) => onChanged(
        MovementFilter(
          range: filter.range,
          type: type,
          employee: filter.employee,
        ),
      );

  Future<void> _pickRange(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: filter.range ?? DateTimeRange(start: now, end: now),
      locale: const Locale('es'),
    );
    if (picked != null) _setRange(picked);
  }

  @override
  Widget build(BuildContext context) {
    final catalogs = context.watch<CatalogController>();
    final employees = context.watch<MovementsController>().employees;
    final hasFilters = filter.type != null ||
        filter.employee != null ||
        (filter.range != null && !rangeRequired);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 8,
        children: [
          _MenuChip<Object>(
            icon: Icons.date_range,
            label: _rangeLabel,
            active: filter.range != null,
            options: [
              if (!rangeRequired) (null, 'Todas las fechas'),
              for (final period in DashPeriod.values)
                (period, _presetLabel(period)),
              ('custom', 'Elegir fechas…'),
            ],
            onSelected: (choice) => switch (choice) {
              final DashPeriod period => _setRange(period.range()),
              null => _setRange(null),
              _ => _pickRange(context),
            },
          ),
          for (final type in MovementType.values)
            ChoiceChip(
              label: Text('${type.labelEs}s'),
              selected: filter.type == type,
              showCheckmark: false,
              onSelected: (selected) => _setType(selected ? type : null),
            ),
          if (filter.type == MovementType.income)
            _MenuChip<int>(
              label: catalogs.services
                      .where((s) => s.id == filter.serviceId)
                      .firstOrNull
                      ?.name ??
                  'Servicio',
              active: filter.serviceId != null,
              options: [
                (null, 'Todos los servicios'),
                for (final s in catalogs.services) (s.id, s.name),
              ],
              onSelected: (id) => onChanged(
                MovementFilter(
                  range: filter.range,
                  type: filter.type,
                  serviceId: id,
                  employee: filter.employee,
                ),
              ),
            ),
          if (filter.type == MovementType.expense)
            _MenuChip<int>(
              label: catalogs.expenseCategories
                      .where((c) => c.id == filter.expenseCategoryId)
                      .firstOrNull
                      ?.name ??
                  'Categoría',
              active: filter.expenseCategoryId != null,
              options: [
                (null, 'Todas las categorías'),
                for (final c in catalogs.expenseCategories) (c.id, c.name),
              ],
              onSelected: (id) => onChanged(
                MovementFilter(
                  range: filter.range,
                  type: filter.type,
                  expenseCategoryId: id,
                  employee: filter.employee,
                ),
              ),
            ),
          if (employees.isNotEmpty || filter.employee != null)
            _MenuChip<String>(
              label: filter.employee ?? 'Empleado',
              active: filter.employee != null,
              options: [
                (null, 'Todos los empleados'),
                for (final e in employees) (e, e),
              ],
              onSelected: (employee) => onChanged(
                MovementFilter(
                  range: filter.range,
                  type: filter.type,
                  serviceId: filter.serviceId,
                  expenseCategoryId: filter.expenseCategoryId,
                  employee: employee,
                ),
              ),
            ),
          if (hasFilters)
            TextButton(
              onPressed: () => onChanged(
                MovementFilter(range: rangeRequired ? filter.range : null),
              ),
              child: const Text('Limpiar'),
            ),
        ],
      ),
    );
  }
}

/// Chip that opens a menu. A null option means "no filter".
class _MenuChip<T extends Object> extends StatelessWidget {
  final IconData? icon;
  final String label;
  final bool active;
  final List<(T?, String)> options;
  final ValueChanged<T?> onSelected;

  const _MenuChip({
    this.icon,
    required this.label,
    required this.active,
    required this.options,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    // The index is the menu value: PopupMenuButton ignores a null selection.
    return PopupMenuButton<int>(
      tooltip: label,
      onSelected: (index) => onSelected(options[index].$1),
      itemBuilder: (_) => [
        for (final (index, option) in options.indexed)
          PopupMenuItem(value: index, child: Text(option.$2)),
      ],
      child: Chip(
        avatar: icon == null ? null : Icon(icon, size: 16),
        backgroundColor: active ? context.colors.accent : null,
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            const Icon(Icons.arrow_drop_down, size: 18),
          ],
        ),
      ),
    );
  }
}
