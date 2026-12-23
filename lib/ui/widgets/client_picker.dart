import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../state/clients_controller.dart';
import 'client_avatar.dart';
import 'client_form_dialog.dart';

/// Form field to choose a client from a searchable sheet, or create one there.
class ClientPickerField extends StatelessWidget {
  final int? clientId;
  final ValueChanged<int?> onChanged;
  final bool required;

  const ClientPickerField({
    super.key,
    required this.clientId,
    required this.onChanged,
    this.required = false,
  });

  @override
  Widget build(BuildContext context) {
    final client = context.watch<ClientsController>().byId(clientId);

    return FormField<int>(
      validator: (_) =>
          required && client == null ? 'Elegí un cliente' : null,
      builder: (field) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final picked = await showModalBottomSheet<int>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (_) => const _ClientSheet(),
          );
          if (picked != null) onChanged(picked);
        },
        child: InputDecorator(
          isEmpty: client == null,
          decoration: InputDecoration(
            labelText: required ? 'Cliente' : 'Cliente (opcional)',
            prefixIcon: const Icon(Icons.person_outline),
            errorText: field.errorText,
            suffixIcon: client != null && !required
                ? IconButton(
                    tooltip: 'Quitar cliente',
                    icon: const Icon(Icons.close),
                    onPressed: () => onChanged(null),
                  )
                : const Icon(Icons.search),
          ),
          child: client == null
              ? null
              : Text(
                  client.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16),
                ),
        ),
      ),
    );
  }
}

class _ClientSheet extends StatefulWidget {
  const _ClientSheet();

  @override
  State<_ClientSheet> createState() => _ClientSheetState();
}

class _ClientSheetState extends State<_ClientSheet> {
  String _query = '';

  bool _matches(Client client) {
    final q = _query.trim().toLowerCase();
    return client.name.toLowerCase().contains(q) ||
        (client.phone ?? '').toLowerCase().contains(q);
  }

  Future<void> _create() async {
    final id = await showClientForm(context, initialName: _query.trim());
    if (id != null && mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final clients =
        context.watch<ClientsController>().all.where(_matches).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.85,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                textCapitalization: TextCapitalization.words,
                onChanged: (text) => setState(() => _query = text),
                decoration: const InputDecoration(
                  hintText: 'Buscar por nombre o teléfono',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: clients.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: AppColors.accentDeep,
                        child: Icon(Icons.person_add_alt, color: Colors.white),
                      ),
                      title: Text(
                        _query.trim().isEmpty
                            ? 'Nuevo cliente'
                            : 'Crear “${_query.trim()}”',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.accentDeep,
                        ),
                      ),
                      onTap: _create,
                    );
                  }
                  final client = clients[index - 1];
                  return ListTile(
                    leading: ClientAvatar(name: client.name),
                    title: Text(client.name),
                    subtitle:
                        client.phone == null ? null : Text(client.phone!),
                    onTap: () => Navigator.pop(context, client.id),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
