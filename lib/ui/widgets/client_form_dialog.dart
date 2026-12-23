import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/reminder_rules.dart';
import '../../data/models/models.dart';
import '../../state/clients_controller.dart';
import 'cuban_phone_field.dart';

/// Creates a client, or edits [editing]. Returns the client id once saved, or
/// null when cancelled.
Future<int?> showClientForm(
  BuildContext context, {
  Client? editing,
  String initialName = '',
}) =>
    showDialog<int>(
      context: context,
      builder: (_) =>
          _ClientFormDialog(editing: editing, initialName: initialName),
    );

class _ClientFormDialog extends StatefulWidget {
  final Client? editing;
  final String initialName;

  const _ClientFormDialog({this.editing, required this.initialName});

  @override
  State<_ClientFormDialog> createState() => _ClientFormDialogState();
}

class _ClientFormDialogState extends State<_ClientFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name =
      TextEditingController(text: widget.editing?.name ?? widget.initialName);
  late final String? _legacyPhone =
      cubanDigits(widget.editing?.phone) == null ? widget.editing?.phone : null;
  late final _phone = TextEditingController(
    text: cubanDigits(widget.editing?.phone) ?? widget.editing?.phone ?? '',
  );
  late final _notes = TextEditingController(text: widget.editing?.notes ?? '');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _textOrNull(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final controller = context.read<ClientsController>();
    final editing = widget.editing;
    final client = Client(
      id: editing?.id,
      name: _name.text.trim(),
      phone: cubanDigits(_phone.text) ?? _textOrNull(_phone),
      notes: _textOrNull(_notes),
      createdAt: editing?.createdAt ?? DateTime.now(),
    );
    try {
      final int id;
      if (editing == null) {
        id = await controller.save(client);
      } else {
        await controller.update(client);
        id = editing.id!;
      }
      if (mounted) Navigator.pop(context, id);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'No se pudo guardar. Intentá de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.editing == null ? 'Nuevo cliente' : 'Editar cliente'),
      scrollable: true,
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              autofocus: widget.editing == null,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Nombre'),
              validator: (text) =>
                  (text ?? '').trim().isEmpty ? 'Escribí el nombre' : null,
            ),
            const SizedBox(height: 12),
            CubanPhoneField(
              controller: _phone,
              label: 'Teléfono (opcional)',
              legacy: _legacyPhone,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Notas (opcional)',
                errorText: _error,
              ),
            ),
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
