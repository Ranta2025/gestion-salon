import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/app.dart';
import 'package:gestion_salon/data/db/app_database.dart';
import 'package:gestion_salon/services/backup_service.dart';
import 'package:gestion_salon/services/brand_icon.dart';
import 'package:gestion_salon/services/notification_service.dart';
import 'package:gestion_salon/services/updater.dart';
import 'package:gestion_salon/state/appointments_controller.dart';
import 'package:gestion_salon/state/catalog_controller.dart';
import 'package:gestion_salon/state/clients_controller.dart';
import 'package:gestion_salon/state/dashboard_controller.dart';
import 'package:gestion_salon/state/link_controllers.dart';
import 'package:gestion_salon/state/movements_controller.dart';
import 'package:gestion_salon/state/settings_controller.dart';
import 'package:gestion_salon/state/update_controller.dart';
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

/// A launcher icon without the platform channel.
class SilentBrandIcon extends BrandIcon {
  @override
  Future<void> apply(String paletteId) async {}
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

/// The whole app over an in-memory database.
class AppHarness {
  AppHarness._(BackupService? backup, Updater? updater)
      : settings = SettingsController(
          backup: backup,
          brandIcon: SilentBrandIcon(),
        ),
        updates = UpdateController(updater ?? PlatformUpdater()),
        dashboard = DashboardController(),
        movements = MovementsController(),
        catalogs = CatalogController(),
        appointments =
            AppointmentsController(notificationService: SilentNotifications()),
        clients = ClientsController();

  final SettingsController settings;
  final UpdateController updates;
  final DashboardController dashboard;
  final MovementsController movements;
  final CatalogController catalogs;
  final AppointmentsController appointments;
  final ClientsController clients;

  static Future<AppHarness> create({
    BackupService? backup,
    Updater? updater,
  }) async {
    await initializeDateFormatting('es');
    SharedPreferences.setMockInitialValues({});
    return AppHarness._(backup, updater);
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
        updates: updates,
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
