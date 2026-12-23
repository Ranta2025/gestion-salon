import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/repositories/catalog_repository.dart';
import '../../../state/catalog_controller.dart';
import '../../widgets/amount_field.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/ios_card.dart';

/// Configurable catalogs: services (with saved price) and expense
/// categories. Deactivating keeps history intact.
class CatalogsScreen extends StatelessWidget {
  const CatalogsScreen({super.key});

  Future<void> _editService(BuildContext context, [ServiceItem? existing]) {
    final controller = context.read<CatalogController>();
    return showDialog<void>(
      context: context,
      builder: (_) => _EntryDialog(
        title: existing == null ? 'Nuevo servicio' : 'Editar servicio',
        initialName: existing?.name ?? '',
        initialPrice: existing?.price ?? 0,
        withPrice: true,
        onSave: (name, price) => controller.saveService(
          ServiceItem(
            id: existing?.id,
            name: name,
            price: price,
            active: existing?.active ?? true,
          ),
        ),
      ),
    );
  }

  Future<void> _editCategory(
    BuildContext context, [
    ExpenseCategory? existing,
  ]) {
    final controller = context.read<CatalogController>();
    return showDialog<void>(
      context: context,
      builder: (_) => _EntryDialog(
        title: existing == null ? 'Nueva categoría' : 'Editar categoría',
        initialName: existing?.name ?? '',
        onSave: (name, _) => controller.saveExpenseCategory(
          ExpenseCategory(
            id: existing?.id,
            name: name,
            active: existing?.active ?? true,
          ),
        ),
      ),
    );
  }

  Future<void> _delete(
    BuildContext context, {
    required String name,
    required Future<void> Function() onDelete,
  }) async {
    final confirmed = await confirmDialog(
      context,
      title: 'Eliminar',
      message: '¿Eliminar "$name"? Si ya tiene movimientos se desactiva en '
          'lugar de borrarse, para conservar el historial.',
      confirmLabel: 'Eliminar',
    );
    if (!confirmed) return;
    try {
      await onDelete();
    } catch (_) {
      if (context.mounted) {
        showMessage(context, 'No se pudo eliminar. Intentá de nuevo.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CatalogController>();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Catálogos'),
          bottom: TabBar(
            labelColor: context.colors.accentDeep,
            unselectedLabelColor: context.colors.textSecondary,
            indicatorColor: context.colors.accentDeep,
            tabs: [
              Tab(text: 'Servicios'),
              Tab(text: 'Categorías de gasto'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _CatalogList(
              addLabel: 'Agregar servicio',
              onAdd: () => _editService(context),
              entries: [
                for (final service in controller.services)
                  _CatalogTile(
                    name: service.name,
                    detail: service.price > 0
                        ? Formatters.money(service.price)
                        : 'Sin precio guardado',
                    active: service.active,
                    onToggle: () => controller.toggleService(service),
                    onEdit: () => _editService(context, service),
                    onDelete: () => _delete(
                      context,
                      name: service.name,
                      onDelete: () => controller.deleteService(service.id!),
                    ),
                  ),
              ],
            ),
            _CatalogList(
              addLabel: 'Agregar categoría',
              onAdd: () => _editCategory(context),
              entries: [
                for (final category in controller.expenseCategories)
                  _CatalogTile(
                    name: category.name,
                    active: category.active,
                    onToggle: () => controller.toggleExpenseCategory(category),
                    onEdit: () => _editCategory(context, category),
                    onDelete: () => _delete(
                      context,
                      name: category.name,
                      onDelete: () =>
                          controller.deleteExpenseCategory(category.id!),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogList extends StatelessWidget {
  final String addLabel;
  final VoidCallback onAdd;
  final List<Widget> entries;

  const _CatalogList({
    required this.addLabel,
    required this.onAdd,
    required this.entries,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: Text(addLabel),
          onPressed: onAdd,
        ),
        const SizedBox(height: 12),
        for (final entry in entries)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: entry),
      ],
    );
  }
}

/// Tap to edit; the switch hides it from the forms without deleting it.
class _CatalogTile extends StatelessWidget {
  final String name;
  final String? detail;
  final bool active;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CatalogTile({
    required this.name,
    required this.active,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
    this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final subtitle = active ? detail : 'Desactivado';
    return IosCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
        onTap: onEdit,
        title: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: active ? context.colors.textPrimary : context.colors.textSecondary,
          ),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle,
                style: TextStyle(color: context.colors.textSecondary),
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(
              value: active,
              activeTrackColor: context.colors.incomeDeep,
              onChanged: (_) => onToggle(),
            ),
            IconButton(
              tooltip: 'Eliminar $name',
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryDialog extends StatefulWidget {
  final String title;
  final String initialName;
  final double initialPrice;
  final bool withPrice;
  final Future<void> Function(String name, double price) onSave;

  const _EntryDialog({
    required this.title,
    required this.initialName,
    required this.onSave,
    this.initialPrice = 0,
    this.withPrice = false,
  });

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName);
  late final _price = TextEditingController(
    text: widget.initialPrice > 0
        ? Formatters.amountInput(widget.initialPrice)
        : '',
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    String error;
    try {
      await widget.onSave(
        _name.text.trim(),
        Formatters.parseAmount(_price.text) ?? 0,
      );
      if (mounted) Navigator.pop(context);
      return;
    } on DuplicateNameException {
      error = 'Ya existe uno con ese nombre (puede estar desactivado)';
    } catch (_) {
      error = 'No se pudo guardar. Intentá de nuevo.';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              autofocus: widget.initialName.isEmpty,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Nombre',
                errorText: _error,
                errorMaxLines: 2,
              ),
              validator: (text) =>
                  (text ?? '').trim().isEmpty ? 'Escribí el nombre' : null,
            ),
            if (widget.withPrice) ...[
              const SizedBox(height: 12),
              AmountField(
                controller: _price,
                label: 'Precio (opcional)',
                optional: true,
                onSubmitted: _save,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
