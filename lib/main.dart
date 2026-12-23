import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'services/notification_service.dart';
import 'state/appointments_controller.dart';
import 'state/catalog_controller.dart';
import 'state/clients_controller.dart';
import 'state/dashboard_controller.dart';
import 'state/link_controllers.dart';
import 'state/movements_controller.dart';
import 'state/session_controller.dart';
import 'state/settings_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');

  final settings = SettingsController();
  await settings.load();

  // La sesión se resuelve antes del primer frame y antes que los controllers que
  // dependen de ella: si hay token guardado, el gate entra directo al negocio; si
  // no, muestra el login. No llama al servidor acá, solo lee las preferencias.
  final session = SessionController();
  await session.restore();

  // Initial loads fire before the first frame: notifyListeners with no
  // listeners attached is a no-op, so this is safe and avoids the
  // "notify during build" trap of lazy provider creation.
  final dashboard = DashboardController()..refresh();
  final movements = MovementsController()..refresh();
  final clients = ClientsController(session: session)..refresh();
  final catalogs = CatalogController()..refresh();
  final appointments = AppointmentsController()..refresh();

  // After the initial loads, so they don't trigger each other.
  linkControllers(
    settings: settings,
    dashboard: dashboard,
    movements: movements,
    clients: clients,
    catalogs: catalogs,
    appointments: appointments,
  );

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

  // Not awaited: it loads the timezone data and shows the permission dialog,
  // and the first frame must not wait for either. It may fail on platforms
  // without support; reminders won't fire but the app remains usable.
  unawaited(NotificationService().init().catchError((Object _) {}));
}
