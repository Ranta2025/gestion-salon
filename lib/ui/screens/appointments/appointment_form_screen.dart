import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/models/models.dart';
import '../../../state/appointments_controller.dart';
import '../../../state/clients_controller.dart';
import '../../widgets/client_picker.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/form_scaffold.dart';
import '../../widgets/picker_tile.dart';

/// Form to schedule a new appointment, or edit an existing one when
/// [editing] is provided: pick a client, a date and time, and an optional
/// description. Saving persists the appointment and schedules a 24h-before
/// reminder via `AppointmentsController.add`/`update`.
class AppointmentFormScreen extends StatefulWidget {
  final Appointment? editing;
  final int? initialClientId;

  const AppointmentFormScreen({super.key, this.editing, this.initialClientId});

  @override
  State<AppointmentFormScreen> createState() => _AppointmentFormScreenState();
}

class _AppointmentFormScreenState extends State<AppointmentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionCtrl = TextEditingController();

  late DateTime _dateTime;
  int? _clientId;
  bool _saving = false;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    if (editing != null) {
      _dateTime = editing.dateTime;
      _clientId = editing.clientId;
      _descriptionCtrl.text = editing.description ?? '';
    } else {
      final now = DateTime.now();
      _dateTime = DateTime(now.year, now.month, now.day + 1, 10);
      _clientId = widget.initialClientId;
    }
  }

  @override
  void dispose() {
    _descriptionCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    // The field validator already rejected a missing client.
    final client = context.read<ClientsController>().byId(_clientId)!;
    final controller = context.read<AppointmentsController>();
    final description = _descriptionCtrl.text.trim();
    final editing = widget.editing;
    final appointment = Appointment(
      id: editing?.id,
      clientId: client.id!,
      dateTime: _dateTime,
      description: description.isEmpty ? null : description,
      notificationId: editing?.notificationId,
      createdAt: editing?.createdAt ?? DateTime.now(),
      status: editing?.status ?? AppointmentStatus.scheduled,
    );

    setState(() => _saving = true);
    try {
      if (_isEditing) {
        await controller.update(appointment, clientName: client.name);
      } else {
        await controller.add(appointment, clientName: client.name);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMessage(context, 'No se pudo guardar la cita. Intentá de nuevo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: _isEditing ? 'Editar cita' : 'Agendar cita',
      formKey: _formKey,
      saveLabel: _isEditing ? 'Guardar cambios' : 'Agendar',
      saving: _saving,
      onSave: _save,
      children: [
        ClientPickerField(
          clientId: _clientId,
          required: true,
          onChanged: (id) => setState(() => _clientId = id),
        ),
        const SizedBox(height: 12),
        DateTimeFields(
          value: _dateTime,
          firstDate: DateTime.now(),
          onChanged: (value) => setState(() => _dateTime = value),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _descriptionCtrl,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Descripción (opcional)',
            prefixIcon: Icon(Icons.notes),
          ),
        ),
      ],
    );
  }
}
