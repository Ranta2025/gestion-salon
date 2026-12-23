import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/repositories/client_repository.dart';
import '../../../state/clients_controller.dart';
import '../../widgets/ios_card.dart';
import '../../widgets/movement_tile.dart';
import '../../widgets/section_title.dart';

/// Client profile + full visit history (income movements).
class ClientDetailScreen extends StatefulWidget {
  final Client client;

  const ClientDetailScreen({super.key, required this.client});

  @override
  State<ClientDetailScreen> createState() => _ClientDetailScreenState();
}

class _ClientDetailScreenState extends State<ClientDetailScreen> {
  Client get client => widget.client;

  // Loaded once: building it inside build() ran both queries again on every
  // rebuild (keyboard, rotation, dialogs).
  late final Future<(List<Movement>, double)> _visits = _loadVisits();

  Future<(List<Movement>, double)> _loadVisits() {
    final repository = context.read<ClientRepository>();
    return (
      repository.history(client.id!),
      repository.totalSpent(client.id!),
    ).wait;
  }

  Future<void> _edit(BuildContext context) async {
    final nameCtrl = TextEditingController(text: client.name);
    final phoneCtrl = TextEditingController(text: client.phone ?? '');
    final notesCtrl = TextEditingController(text: client.notes ?? '');
    final controller = context.read<ClientsController>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Editar cliente'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'Nombre'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(hintText: 'Teléfono'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: notesCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Notas'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              await controller.update(
                Client(
                  id: client.id,
                  name: name,
                  phone: phoneCtrl.text.trim().isEmpty
                      ? null
                      : phoneCtrl.text.trim(),
                  notes: notesCtrl.text.trim().isEmpty
                      ? null
                      : notesCtrl.text.trim(),
                  createdAt: client.createdAt,
                ),
              );
              if (dialogContext.mounted) Navigator.pop(dialogContext, true);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (saved == true && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar cliente'),
        content: Text(
          '¿Eliminar a ${client.name}? Sus visitas quedarán '
          'registradas pero sin cliente asociado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await context.read<ClientsController>().delete(client.id!);
      if (context.mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(client.name),
        actions: [
          IconButton(
            tooltip: 'Editar',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _edit(context),
          ),
          IconButton(
            tooltip: 'Eliminar',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context),
          ),
        ],
      ),
      body: FutureBuilder<(List<Movement>, double)>(
        future: _visits,
        builder: (context, snapshot) {
          final (history, total) =
              snapshot.data ?? (const <Movement>[], 0.0);

          // One lazy list: a regular client's visits are built on scroll.
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: 2 + (history.isEmpty ? 1 : history.length),
            itemBuilder: (context, index) {
              if (index == 0) return _profileCard(total);
              if (index == 1) {
                return Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 8),
                  child: SectionTitle('Historial de visitas (${history.length})'),
                );
              }
              if (history.isEmpty) {
                return IosCard(
                  child: Text(
                    snapshot.connectionState == ConnectionState.done
                        ? 'Sin visitas registradas'
                        : 'Cargando visitas...',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: IosCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: MovementTile(movement: history[index - 2]),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _profileCard(double total) {
    return IosCard(
      child: Column(
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: AppColors.accent,
            child: Text(
              client.name.characters.first.toUpperCase(),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            client.name,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (client.phone != null)
            Text(
              client.phone!,
              style:
                  const TextStyle(color: AppColors.textSecondary),
            ),
          if (client.notes != null && client.notes!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                client.notes!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: AppColors.income.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Total gastado: ${Formatters.money(total)}',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.incomeDeep,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
