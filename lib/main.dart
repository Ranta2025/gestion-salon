import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'services/notification_service.dart';
import 'state/appointments_controller.dart';
import 'state/catalog_controller.dart';
import 'state/clients_controller.dart';
import 'state/dashboard_controller.dart';
import 'state/movements_controller.dart';
import 'state/session_controller.dart';
import 'state/settings_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');

  final settings = SettingsController();
  await settings.load();

  final notifications = NotificationService();

  // Initial loads fire before the first frame: notifyListeners with no
  // listeners attached is a no-op, so this is safe and avoids the
  // "notify during build" trap of lazy provider creation.
  final dashboard = DashboardController()..refresh();
  final movements = MovementsController()..refresh();
  final clients = ClientsController()..refresh();
  final catalogs = CatalogController()..refresh();
  final appointments = AppointmentsController(
    notificationService: notifications,
  )..refresh();

  // La sesión se resuelve antes del primer frame: si hay token guardado, el
  // gate entra directo al negocio; si no, muestra el login. No llama al
  // servidor en este punto, solo lee las preferencias.
  final session = SessionController();
  await session.restore();

  runApp(
    GestionSalonApp(
      settings: settings,
      dashboard: dashboard,
      movements: movements,
      clients: clients,
      catalogs: catalogs,
      appointments: appointments,
      session: session,
    ),
  );

  // Time zones and the permission prompt are not needed to paint the app, so
  // they wait for the first frame. Setup may fail on platforms without proper
  // support: reminders won't fire, but the rest of the app remains usable.
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      await notifications.init();
    } catch (_) {}
  });
}
