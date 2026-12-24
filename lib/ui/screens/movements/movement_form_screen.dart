import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/labels.dart';
import '../../../data/models/models.dart';
import '../../../state/catalog_controller.dart';
import '../../../state/movements_controller.dart';
import '../../widgets/amount_field.dart';
import '../../widgets/client_picker.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/form_scaffold.dart';
import '../../widgets/picker_tile.dart';
import '../../widgets/segmented_choice.dart';

/// Add/edit form for one movement. Type is locked while editing so a
/// service never ends up pointing at an expense category (or vice versa).
class MovementFormScreen extends StatefulWidget {
  final MovementType initialType;
  final int? initialClientId;
  final Movement? editing;

  const MovementFormScreen({
    super.key,
    this.initialType = MovementType.income,
    this.initialClientId,
    this.editing,
  });

  @override
  State<MovementFormScreen> createState() => _MovementFormScreenState();
}

class _MovementFormScreenState extends State<MovementFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _employeeCtrl = TextEditingController();
  final _supplierCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  late MovementType _type;
  late DateTime _date;
  int? _serviceId;
  int? _expenseCategoryId;
  int? _clientId;
  String _paymentMethod = 'efectivo';
  bool _saving = false;

  /// Text put in the amount by the chosen service. While the user hasn't
  /// changed it, choosing another service replaces it.
  String _suggestedAmount = '';

  bool get _isEditing => widget.editing != null;
  bool get _isIncome => _type == MovementType.income;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _type = editing?.type ?? widget.initialType;
    _date = editing?.date ?? DateTime.now();
    _clientId = widget.initialClientId;
    if (editing != null) {
      _serviceId = editing.serviceId;
      _expenseCategoryId = editing.expenseCategoryId;
      _clientId = editing.clientId;
      _paymentMethod = editing.paymentMethod;
      _amountCtrl.text = Formatters.amountInput(editing.amount);
      _employeeCtrl.text = editing.employee ?? '';
      _supplierCtrl.text = editing.supplier ?? '';
      _noteCtrl.text = editing.note ?? '';
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _employeeCtrl.dispose();
    _supplierCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _chooseService(ServiceItem service) {
    setState(() => _serviceId = service.id);
    final text = _amountCtrl.text.trim();
    if (service.price > 0 && (text.isEmpty || text == _suggestedAmount)) {
      _suggestedAmount = Formatters.amountInput(service.price);
      _amountCtrl.text = _suggestedAmount;
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    String? textOrNull(TextEditingController controller) {
      final text = controller.text.trim();
      return text.isEmpty ? null : text;
    }

    final movement = Movement(
      id: widget.editing?.id,
      type: _type,
      amount: Formatters.parseAmount(_amountCtrl.text)!,
      date: _date,
      serviceId: _isIncome ? _serviceId : null,
      expenseCategoryId: _isIncome ? null : _expenseCategoryId,
      clientId: _isIncome ? _clientId : null,
      employee: _isIncome ? textOrNull(_employeeCtrl) : null,
      supplier: _isIncome ? null : textOrNull(_supplierCtrl),
      paymentMethod: _paymentMethod,
      note: textOrNull(_noteCtrl),
      createdAt: widget.editing?.createdAt ?? DateTime.now(),
    );

    setState(() => _saving = true);
    final controller = context.read<MovementsController>();
    try {
      if (_isEditing) {
        await controller.update(movement);
      } else {
        await controller.add(movement);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMessage(context, 'No se pudo guardar. Intentá de nuevo.');
    }
  }

  /// A charge recorded from an appointment has no category: editing its note
  /// must not force choosing one.
  bool get _categoryOptional {
    final editing = widget.editing;
    return editing != null &&
        editing.serviceId == null &&
        editing.expenseCategoryId == null;
  }

  Widget _serviceField(List<ServiceItem> all) {
    // The saved service stays available even if it was deactivated later.
    final options =
        all.where((s) => s.active || s.id == widget.editing?.serviceId);
    return DropdownButtonFormField<ServiceItem>(
      key: const ValueKey('service'),
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      isExpanded: true,
      initialValue: options.where((s) => s.id == _serviceId).firstOrNull,
      decoration: const InputDecoration(
        labelText: 'Servicio',
        prefixIcon: Icon(Icons.content_cut),
      ),
      items: [
        for (final service in options)
          DropdownMenuItem(
            value: service,
            child: Text(
              service.price > 0
                  ? '${service.name} · ${Formatters.money(service.price)}'
                  : service.name,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (service) => _chooseService(service!),
      validator: (service) =>
          service == null && !_categoryOptional ? 'Elegí un servicio' : null,
    );
  }

  Widget _categoryField(List<ExpenseCategory> all) {
    final options = all
        .where((c) => c.active || c.id == widget.editing?.expenseCategoryId);
    return DropdownButtonFormField<ExpenseCategory>(
      key: const ValueKey('category'),
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      isExpanded: true,
      initialValue:
          options.where((c) => c.id == _expenseCategoryId).firstOrNull,
      decoration: const InputDecoration(
        labelText: 'Categoría',
        prefixIcon: Icon(Icons.category_outlined),
      ),
      items: [
        for (final category in options)
          DropdownMenuItem(
            value: category,
            child: Text(category.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (category) =>
          setState(() => _expenseCategoryId = category!.id),
      validator: (category) =>
          category == null && !_categoryOptional ? 'Elegí una categoría' : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalogs = context.watch<CatalogController>();
    final employees = context.watch<MovementsController>().employees;
    final kind = _isIncome ? 'ingreso' : 'gasto';

    return FormScaffold(
      title: _isEditing ? 'Editar $kind' : 'Nuevo $kind',
      formKey: _formKey,
      saveLabel: _isEditing ? 'Guardar cambios' : 'Guardar $kind',
      saving: _saving,
      onSave: _save,
      children: [
        if (!_isEditing) ...[
          SegmentedChoice(
            options: {
              for (final type in MovementType.values) type: type.labelEs,
            },
            selected: _type,
            onChanged: (type) => setState(() => _type = type),
          ),
          const SizedBox(height: 16),
        ],
        AmountField(controller: _amountCtrl, label: 'Monto', prominent: true),
        const SizedBox(height: 20),
        if (_isIncome)
          _serviceField(catalogs.services)
        else
          _categoryField(catalogs.expenseCategories),
        const SizedBox(height: 12),
        if (_isIncome) ...[
          ClientPickerField(
            clientId: _clientId,
            onChanged: (id) => setState(() => _clientId = id),
          ),
          const SizedBox(height: 12),
        ],
        DateTimeFields(
          value: _date,
          onChanged: (date) => setState(() => _date = date),
        ),
        const SizedBox(height: 16),
        Text(
          'Método de pago',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: context.colors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            for (final method in Labels.paymentMethods)
              ChoiceChip(
                label: Text(Labels.payment(method)),
                selected: _paymentMethod == method,
                showCheckmark: false,
                onSelected: (_) => setState(() => _paymentMethod = method),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_isIncome) ...[
          TextFormField(
            controller: _employeeCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Empleado (opcional)',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
          ),
          if (employees.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final employee in employees)
                    ActionChip(
                      label: Text(employee),
                      onPressed: () => _employeeCtrl.text = employee,
                    ),
                ],
              ),
            ),
        ] else
          TextFormField(
            controller: _supplierCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Proveedor (opcional)',
              prefixIcon: Icon(Icons.storefront_outlined),
            ),
          ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _noteCtrl,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nota (opcional)',
            prefixIcon: Icon(Icons.notes),
          ),
        ),
      ],
    );
  }
}
