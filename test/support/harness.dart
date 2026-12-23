import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/app.dart';
import 'package:gestion_salon/data/db/app_database.dart';
import 'package:gestion_salon/services/api_client.dart';
import 'package:gestion_salon/services/backup_service.dart';
import 'package:gestion_salon/services/notification_service.dart';
import 'package:gestion_salon/services/session_service.dart';
import 'package:gestion_salon/state/appointments_controller.dart';
import 'package:gestion_salon/state/catalog_controller.dart';
import 'package:gestion_salon/state/clients_controller.dart';
import 'package:gestion_salon/state/dashboard_controller.dart';
import 'package:gestion_salon/state/link_controllers.dart';
import 'package:gestion_salon/state/movements_controller.dart';
import 'package:gestion_salon/state/session_controller.dart';
import 'package:gestion_salon/state/settings_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Notifications without the platform plugin.
class SilentNotifications extends NotificationService {
  @override
  Future<int?> scheduleAppointmentReminder({
    required int appointmentId,
    required DateTime appointmentAt,
    required String clientName,
    String? description,
  }) async =>
      null;

  @override
  Future<void> cancelReminder(int notificationId) async {}
}

/// Opens an in-memory database with the production schema and injects it.
Future<Database> openTestDatabase() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) => AppDatabase.createSchemaForTest(db),
      singleInstance: false,
    ),
  );
  AppDatabase.debugSetDatabase(db);
  return db;
}

/// The whole app over an in-memory database and a fake salon server.
class AppHarness {
  AppHarness._(this.session, BackupService? backup)
      : settings = SettingsController(backup: backup),
        dashboard = DashboardController(),
        movements = MovementsController(),
        catalogs = CatalogController(),
        appointments =
            AppointmentsController(notificationService: SilentNotifications()),
        clients = ClientsController(session: session);

  final SessionController session;
  final SettingsController settings;
  final DashboardController dashboard;
  final MovementsController movements;
  final CatalogController catalogs;
  final AppointmentsController appointments;
  final ClientsController clients;

  /// Signed in unless [signedIn] is false. The server has no clients.
  static Future<AppHarness> create({
    bool signedIn = true,
    BackupService? backup,
    Future<http.Response> Function(http.Request)? server,
  }) async {
    await initializeDateFormatting('es');
    SharedPreferences.setMockInitialValues(
      signedIn ? {'api_token': 'tok', 'api_salon_id': 's1'} : {},
    );
    final session = SessionController(
      session: SessionService(
        api: ApiClient(
          baseUrl: 'https://salon.test/api/v1',
          client: MockClient(
            server ?? (_) async => http.Response('{"clients":[]}', 200),
          ),
        ),
      ),
    );
    await session.restore();
    return AppHarness._(session, backup);
  }

  /// Loads everything and links the controllers, like `main()` does.
  Future<void> refreshAll() async {
    await settings.load();
    await catalogs.refresh();
    await movements.refresh();
    await clients.refresh();
    await appointments.refresh();
    await dashboard.refresh();
    if (_linked) return;
    _linked = true;
    linkControllers(
      dashboard: dashboard,
      movements: movements,
      clients: clients,
      catalogs: catalogs,
      appointments: appointments,
    );
  }

  bool _linked = false;

  Widget get app => GestionSalonApp(
        settings: settings,
        dashboard: dashboard,
        movements: movements,
        clients: clients,
        catalogs: catalogs,
        appointments: appointments,
        session: session,
      );
}

/// Lets database futures (real async) finish and repaints.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 80));
  }
}

/// Mounts the app and waits for the branded splash to hand off.
Future<void> openApp(WidgetTester tester, AppHarness harness) async {
  await tester.pumpWidget(harness.app);
  await tester.pump(const Duration(milliseconds: 2300));
  await settle(tester);
}
