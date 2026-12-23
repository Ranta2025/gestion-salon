import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/repositories/client_repository.dart';
import '../../../state/clients_controller.dart';
import '../../../state/movements_controller.dart';
import '../../widgets/client_avatar.dart';
import '../../widgets/client_form_dialog.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/ios_card.dart';
import '../../widgets/movement_tile.dart';
import '../../widgets/notice_banner.dart';
import '../../widgets/section_title.dart';
import '../appointments/appointment_form_screen.dart';
import '../movements/movement_form_screen.dart';

/// Client profile + full visit history (income movements).
class ClientDetailScreen extends StatefulWidget {
  final Client client;

  const ClientDetailScreen({super.key, required this.client});

  @override
  State<ClientDetailScreen> createState() => _ClientDetailScreenState();
}

class _ClientDetailScreenState extends State<ClientDetailScreen> {
  late final MovementsController _movements;
  List<Movement>? _history;
  bool _failed = false;

  int get _id => widget.client.id!;

  @override
  void initState() {
    super.initState();
    _movements = context.read<MovementsController>();
    // A visit added or edited from here has to show up on return.
    _movements.revision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _movements.revision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final history = await context.read<ClientRepository>().history(_id);
      if (mounted) {
        setState(() {
          _history = history;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _delete(Client client) async {
    final controller = context.read<ClientsController>();
    final confirmed = await confirmDialog(
      context,
      title: 'Eliminar cliente',
      message: '¿Eliminar a ${client.name}? Sus visitas quedarán '
          'registradas pero sin cliente asociado.'
          '${client.remoteId == null ? '' : '\n\nSe borra solo de este '
              'teléfono: si sigue en el salón, vuelve a aparecer.'}',
      confirmLabel: 'Eliminar',
    );
    if (!confirmed) return;
    try {
      await controller.delete(_id);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        showMessage(context, 'No se pudo eliminar. Intentá de nuevo.');
      }
    }
  }

  Future<void> _open(Widget screen) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => screen,
          fullscreenDialog: true,
        ),
      );

  @override
  Widget build(BuildContext context) {
    // The live record, so an edit shows without leaving the screen.
    final client =
        context.watch<ClientsController>().byId(_id) ?? widget.client;
    final history = _history;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ficha del cliente'),
        actions: [
          IconButton(
            tooltip: 'Editar',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showClientForm(context, editing: client),
          ),
          IconButton(
            tooltip: 'Eliminar',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(client),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: 1 + (history?.length ?? 0),
        itemBuilder: (context, index) {
          if (index == 0) return _header(client, history);
          final movement = history![index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: IosCard(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              onTap: () => _open(MovementFormScreen(editing: movement)),
              child: MovementTile(movement: movement, showClient: false),
            ),
          );
        },
      ),
    );
  }

  Widget _header(Client client, List<Movement>? history) {
    final notes = client.notes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IosCard(
          child: Column(
            children: [
              ClientAvatar(name: client.name, radius: 32),
              const SizedBox(height: 12),
              Text(
                client.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (client.phone != null)
                SelectableText(
                  client.phone!,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _stat('Visitas', '${history?.length ?? '–'}'),
                  _stat(
                    'Total gastado',
                    history == null
                        ? '–'
                        : Formatters.money(
                            history.fold<double>(0, (s, m) => s + m.amount),
                          ),
                  ),
                  _stat(
                    'Última visita',
                    history == null || history.isEmpty
                        ? '–'
                        : DateHelpers.relativeDay(history.first.date),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (notes != null && notes.isNotEmpty) ...[
          const SizedBox(height: 12),
          // Allergies and the like matter before every service.
          NoticeBanner(icon: Icons.sticky_note_2_outlined, text: notes),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.event_available_outlined),
                label: const Text('Agendar'),
                onPressed: () =>
                    _open(AppointmentFormScreen(initialClientId: client.id)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.incomeDeep,
                ),
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Cobrar'),
                onPressed: () =>
                    _open(MovementFormScreen(initialClientId: client.id)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const SectionTitle('Historial de visitas'),
        const SizedBox(height: 8),
        if (_failed)
          EmptyState(
            icon: Icons.error_outline,
            message: 'No se pudo leer el historial',
            actionLabel: 'Reintentar',
            onAction: _load,
          )
        else if (history == null)
          const Center(child: CircularProgressIndicator())
        else if (history.isEmpty)
          const EmptyState(
            icon: Icons.content_cut,
            message: 'Sin visitas registradas',
          ),
      ],
    );
  }

  Widget _stat(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style:
                const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
