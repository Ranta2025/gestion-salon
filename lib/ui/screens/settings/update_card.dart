import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../state/update_controller.dart';
import '../../widgets/ios_card.dart';

/// Installed version and the search for a newer one. The state lives in
/// [UpdateController], so leaving Ajustes does not stop a download.
class UpdateCard extends StatefulWidget {
  const UpdateCard({super.key});

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  @override
  void initState() {
    super.initState();
    context.read<UpdateController>().loadInstalled();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<UpdateController>();
    final installed = controller.installed;
    final available = controller.available;
    final message = controller.message;
    final progress = controller.progress;
    final knownProgress = progress != null && progress >= 0 ? progress : null;
    final busy = controller.checking || controller.downloading;

    final String label;
    if (controller.checking) {
      label = 'Buscando…';
    } else if (controller.downloading) {
      label = knownProgress == null
          ? 'Descargando…'
          : 'Descargando… ${(knownProgress * 100).round()} %';
    } else if (available != null) {
      label = 'Descargar e instalar';
    } else {
      label = 'Buscar actualizaciones';
    }

    final secondary = TextStyle(fontSize: 13, color: context.colors.textSecondary);
    return IosCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            installed == null ? 'Versión…' : 'Versión ${installed.name}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (available != null) ...[
            const SizedBox(height: 8),
            Text(
              'Hay una versión nueva: ${available.versionName}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: context.colors.accentDeep,
              ),
            ),
            if (available.notes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(available.notes, style: secondary),
            ],
          ],
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(message, style: secondary),
          ],
          if (busy) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: knownProgress,
              minHeight: 6,
              borderRadius: BorderRadius.circular(6),
            ),
          ],
          const SizedBox(height: 12),
          if (available == null)
            OutlinedButton.icon(
              icon: const Icon(Icons.system_update_outlined),
              label: Text(label),
              onPressed: busy ? null : controller.check,
            )
          else
            FilledButton.icon(
              icon: const Icon(Icons.download_outlined),
              label: Text(label),
              onPressed: busy ? null : controller.install,
            ),
          // A download that fails may have been replaced by a newer release.
          if (available != null && message != null && !busy) ...[
            const SizedBox(height: 4),
            TextButton(
              onPressed: controller.check,
              child: const Text('Buscar de nuevo'),
            ),
          ],
        ],
      ),
    );
  }
}
