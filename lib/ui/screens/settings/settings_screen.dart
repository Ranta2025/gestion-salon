import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../state/appointments_controller.dart';
import '../../../state/catalog_controller.dart';
import '../../../state/clients_controller.dart';
import '../../../state/dashboard_controller.dart';
import '../../../state/movements_controller.dart';
import '../../../state/settings_controller.dart';
import '../../../state/whatsapp_controller.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/form_sheet.dart';
import '../../widgets/ios_card.dart';
import '../../widgets/section_title.dart';
import '../cash_close/cash_close_history_screen.dart';
import '../catalogs/catalogs_screen.dart';
import 'monthly_goal.dart';
import 'palette_picker.dart';
import 'update_card.dart';
import 'whatsapp_screen.dart';

/// Settings: currency, monthly goal, catalogs, cash-close history and local
/// backup/restore.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _runBackupAction(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    final controller = context.read<SettingsController>();
    await action();
    final message = controller.lastMessage;
    if (message != null && context.mounted) showMessage(context, message);
  }

  Future<void> _restore(BuildContext context) async {
    final controller = context.read<SettingsController>();
    final confirmed = await confirmDialog(
      context,
      title: 'Restaurar respaldo',
      message:
          'Los datos de este teléfono se reemplazan por los del archivo '
          'y no se puede deshacer. Si no estás seguro, exportá un respaldo '
          'antes.',
      confirmLabel: 'Elegir archivo',
    );
    if (confirmed && context.mounted) {
      final reload = _reloadEverything(context);
      await _runBackupAction(
        context,
        () => controller.importBackup(onRestored: reload),
      );
    }
  }

  /// Every screen keeps its data in memory, so after a restore all of them
  /// have to load the new one. The dashboard follows the movements.
  Future<void> Function() _reloadEverything(BuildContext context) {
    final catalogs = context.read<CatalogController>();
    final clients = context.read<ClientsController>();
    final movements = context.read<MovementsController>();
    final appointments = context.read<AppointmentsController>();
    final dashboard = context.read<DashboardController>();
    return () async {
      await catalogs.refresh();
      await clients.refresh();
      await movements.refresh();
      await dashboard.refresh();
      await appointments.rebuildReminders();
    };
  }

  void _push(BuildContext context, Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SettingsController>();
    final goal = context.watch<DashboardController>().goal;
    final whatsApp = context.watch<WhatsAppController>();

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          const SectionTitle('Negocio'),
          const SizedBox(height: 8),
          IosCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _SettingTile(
                  icon: Icons.payments_outlined,
                  title: 'Moneda',
                  value: controller.currencySymbol,
                  onTap: () => showFormSheet<void>(
                    context,
                    builder: (_) => const _CurrencySheet(),
                  ),
                ),
                const Divider(),
                _SettingTile(
                  icon: Icons.flag_outlined,
                  title: 'Meta mensual',
                  value: goal == null
                      ? 'Sin definir'
                      : Formatters.money(goal.amount),
                  onTap: () => editMonthlyGoal(context),
                ),
                const Divider(),
                _SettingTile(
                  icon: Icons.dashboard_customize_outlined,
                  title: 'Servicios y categorías',
                  onTap: () => _push(context, const CatalogsScreen()),
                ),
                const Divider(),
                _SettingTile(
                  icon: Icons.lock_outline,
                  title: 'Cierres de caja',
                  onTap: () => _push(context, const CashCloseHistoryScreen()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (whatsApp.supported) ...[
            const SectionTitle('Recordatorios'),
            const SizedBox(height: 8),
            IosCard(
              padding: EdgeInsets.zero,
              child: _SettingTile(
                icon: Icons.chat_outlined,
                title: 'Recordatorios por WhatsApp',
                value: whatsApp.linked
                    ? 'Salen dos días antes de cada cita'
                    : whatsApp.dropped
                        ? 'WhatsApp se desvinculó: tocá para arreglarlo'
                        : 'Sin vincular',
                onTap: () => _push(context, const WhatsAppScreen()),
              ),
            ),
            const SizedBox(height: 20),
          ],
          const SectionTitle('Apariencia'),
          const SizedBox(height: 8),
          const PalettePicker(),
          const SizedBox(height: 8),
          Text(
            'El ícono de la app cambia al salir. En algunos teléfonos se mueve '
            'de lugar en la pantalla de inicio.',
            style: TextStyle(
              fontSize: 12,
              color: context.colors.textSecondary,
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle('Respaldo de datos'),
          const SizedBox(height: 8),
          IosCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Un archivo con todos tus datos. Guardalo fuera del teléfono '
                  '(Drive, WhatsApp, PC) y restauralo si cambiás de equipo.',
                  style: TextStyle(
                    fontSize: 13,
                    color: context.colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.upload_outlined),
                  label: Text(controller.busy ? 'Trabajando…' : 'Exportar'),
                  onPressed: controller.busy
                      ? null
                      : () =>
                            _runBackupAction(context, controller.exportBackup),
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Restaurar un respaldo'),
                  onPressed: controller.busy ? null : () => _restore(context),
                ),
              ],
            ),
          ),
          // Other systems don't let an app install its own update.
          if (defaultTargetPlatform == TargetPlatform.android) ...const [
            SizedBox(height: 20),
            SectionTitle('Versión de la app'),
            SizedBox(height: 8),
            UpdateCard(),
          ],
          const SizedBox(height: 16),
          Text(
            'La app funciona sin internet: tus datos se guardan solo en este '
            'teléfono. Solo se conecta para buscar una actualización y, si '
            'vinculás WhatsApp, para mandar los recordatorios.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: context.colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _SettingTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback onTap;

  const _SettingTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.value,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: value == null
          ? null
          : Text(
              value!,
              style: TextStyle(color: context.colors.textSecondary),
            ),
      trailing: Icon(Icons.chevron_right, color: context.colors.textSecondary),
      onTap: onTap,
    );
  }
}

class _CurrencySheet extends StatefulWidget {
  const _CurrencySheet();

  @override
  State<_CurrencySheet> createState() => _CurrencySheetState();
}

class _CurrencySheetState extends State<_CurrencySheet> {
  final _formKey = GlobalKey<FormState>();
  late final _symbol = TextEditingController(
    text: context.read<SettingsController>().currencySymbol,
  );

  @override
  void dispose() {
    _symbol.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    await context.read<SettingsController>().setCurrency(_symbol.text);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return FormSheet(
      title: 'Moneda',
      formKey: _formKey,
      onSave: _save,
      children: [
        TextFormField(
          controller: _symbol,
          autofocus: true,
          maxLength: 4,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          onFieldSubmitted: (_) => _save(),
          validator: (text) =>
              (text ?? '').trim().isEmpty ? 'Escribí el símbolo' : null,
          decoration: const InputDecoration(
            labelText: 'Símbolo',
            prefixIcon: Icon(Icons.payments_outlined),
          ),
        ),
      ],
    );
  }
}
