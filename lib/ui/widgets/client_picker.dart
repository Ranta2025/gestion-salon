import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/client_search.dart';
import '../../state/clients_controller.dart';
import 'client_avatar.dart';
import 'client_form_sheet.dart';
import 'form_sheet.dart';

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
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      validator: (_) =>
          required && client == null ? 'Elegí un cliente' : null,
      builder: (field) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final picked = await showFormSheet<int>(
            context,
            builder: (_) => const _ClientSheet(),
          );
          if (picked == null) return;
          onChanged(picked);
          field.didChange(picked);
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

  Future<void> _create() async {
    final id = await showClientForm(context, initialName: _query.trim());
    if (id != null && mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final clients =
        context.watch<ClientsController>().all.where((c) => matchesClient(c, _query)).toList();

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
                      leading: CircleAvatar(
                        backgroundColor: context.colors.accentDeep,
                        child: Icon(Icons.person_add_alt, color: Colors.white),
                      ),
                      title: Text(
                        _query.trim().isEmpty
                            ? 'Nuevo cliente'
                            : 'Crear “${_query.trim()}”',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: context.colors.accentDeep,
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
