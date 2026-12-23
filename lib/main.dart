import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'services/notification_service.dart';
import 'services/updater.dart';
import 'services/whatsapp_gateway.dart';
import 'state/appointments_controller.dart';
import 'state/catalog_controller.dart';
import 'state/clients_controller.dart';
import 'state/dashboard_controller.dart';
import 'state/link_controllers.dart';
import 'state/movements_controller.dart';
import 'state/settings_controller.dart';
import 'state/update_controller.dart';
import 'state/whatsapp_controller.dart';
import 'ui/screens/splash/splash_screen.dart';

// Android starts it by name: it has to be part of the program.
export 'services/whatsapp_worker.dart' show whatsappWorker;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');

  final settings = SettingsController();
  await settings.load();

  // Initial loads fire before the first frame: notifyListeners with no
  // listeners attached is a no-op, so this is safe and avoids the
  // "notify during build" trap of lazy provider creation.
  final dashboard = DashboardController()..refresh();
  final movements = MovementsController()..refresh();
  final clients = ClientsController()..refresh();
  final catalogs = CatalogController()..refresh();
  final appointments = AppointmentsController()..refresh();
  final whatsApp = WhatsAppController(PlatformWhatsApp())..refresh();

  // After the initial loads, so they don't trigger each other.
  linkControllers(
    dashboard: dashboard,
    movements: movements,
    clients: clients,
    catalogs: catalogs,
    appointments: appointments,
    whatsApp: whatsApp,
  );
  AppLifecycleListener(onResume: whatsApp.refresh);

  await SplashScreen.preload(settings.palette);
  runApp(
    GestionSalonApp(
      settings: settings,
      dashboard: dashboard,
      movements: movements,
      clients: clients,
      catalogs: catalogs,
      appointments: appointments,
      updates: UpdateController(PlatformUpdater()),
      whatsApp: whatsApp,
    ),
  );

  // Not awaited: it loads the timezone data and shows the permission dialog,
  // and the first frame must not wait for either. It may fail on platforms
  // without support; reminders won't fire but the app remains usable.
  unawaited(NotificationService().init().catchError((Object _) {}));
}
