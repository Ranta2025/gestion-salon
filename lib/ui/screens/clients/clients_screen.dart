import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/models.dart';
import '../../../state/clients_controller.dart';
import '../../widgets/client_avatar.dart';
import '../../widgets/client_form_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/ios_card.dart';
import '../../widgets/notice_banner.dart';
import 'client_detail_screen.dart';

class ClientsScreen extends StatefulWidget {
  const ClientsScreen({super.key});

  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> {
  late final _searchCtrl =
      TextEditingController(text: context.read<ClientsController>().query);

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchCtrl.clear();
    context.read<ClientsController>().search('');
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ClientsController>();
    final clients = controller.clients;
    final searching = controller.query.trim().isNotEmpty;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _searchCtrl,
            onChanged: controller.search,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Buscar por nombre o teléfono',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: controller.query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Borrar búsqueda',
                      icon: const Icon(Icons.close),
                      onPressed: _clearSearch,
                    ),
            ),
          ),
        ),
        SizedBox(
          height: 4,
          child: controller.syncing
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: LinearProgressIndicator(minHeight: 2),
                )
              : null,
        ),
        if (controller.stale && !controller.syncing)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: NoticeBanner(
              icon: Icons.cloud_off_outlined,
              text: controller.error ??
                  'Sin conexión con el salón. La lista puede estar '
                      'desactualizada.',
              actionLabel: 'Reintentar',
              onAction: controller.refresh,
            ),
          ),
        Expanded(
          child: clients.isEmpty
              ? Center(
                  child: controller.loading
                      ? const CircularProgressIndicator()
                      : SingleChildScrollView(
                          child: searching
                              ? EmptyState(
                                  icon: Icons.search_off,
                                  message: 'Nadie coincide con '
                                      '“${controller.query.trim()}”',
                                  actionLabel: 'Crear cliente',
                                  onAction: () => showClientForm(
                                    context,
                                    initialName: controller.query.trim(),
                                  ),
                                )
                              : EmptyState(
                                  icon: Icons.people_outline,
                                  message: 'Todavía no hay clientes',
                                  actionLabel: 'Agregar el primero',
                                  onAction: () => showClientForm(context),
                                ),
                        ),
                )
              : RefreshIndicator(
                  onRefresh: controller.refresh,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: clients.length,
                    itemBuilder: (_, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _ClientCard(client: clients[index]),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _ClientCard extends StatelessWidget {
  final Client client;

  const _ClientCard({required this.client});

  @override
  Widget build(BuildContext context) {
    final phone = client.phone;
    return IosCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ClientDetailScreen(client: client),
        ),
      ),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: ClientAvatar(name: client.name),
        title: Text(
          client.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: phone == null
            ? null
            : Text(
                phone,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
        trailing:
            const Icon(Icons.chevron_right, color: AppColors.textSecondary),
      ),
    );
  }
}
