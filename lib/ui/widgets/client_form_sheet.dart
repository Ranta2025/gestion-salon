import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/reminder_rules.dart';
import '../../data/models/models.dart';
import '../../state/clients_controller.dart';
import 'cuban_phone_field.dart';
import 'form_sheet.dart';

/// Creates a client, or edits [editing]. Returns the client id once saved, or
/// null when cancelled.
Future<int?> showClientForm(
  BuildContext context, {
  Client? editing,
  String initialName = '',
}) =>
    showFormSheet<int>(
      context,
      builder: (_) =>
          _ClientFormSheet(editing: editing, initialName: initialName),
    );

class _ClientFormSheet extends StatefulWidget {
  final Client? editing;
  final String initialName;

  const _ClientFormSheet({this.editing, required this.initialName});

  @override
  State<_ClientFormSheet> createState() => _ClientFormSheetState();
}

class _ClientFormSheetState extends State<_ClientFormSheet> {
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
    return FormSheet(
      title: widget.editing == null ? 'Nuevo cliente' : 'Editar cliente',
      formKey: _formKey,
      saving: _saving,
      error: _error,
      onSave: _save,
      children: [
        TextFormField(
          controller: _name,
          autofocus: widget.editing == null,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          decoration: const InputDecoration(
            labelText: 'Nombre',
            prefixIcon: Icon(Icons.person_outline),
          ),
          validator: (text) =>
              (text ?? '').trim().isEmpty ? 'Escribí el nombre' : null,
        ),
        const SizedBox(height: 12),
        CubanPhoneField(
          controller: _phone,
          label: 'Teléfono',
          legacy: _legacyPhone,
          onContact: (name) {
            if (_name.text.trim().isEmpty) _name.text = name;
          },
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _notes,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Notas (opcional)',
            prefixIcon: Icon(Icons.notes),
          ),
        ),
      ],
    );
  }
}
