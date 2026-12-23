import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/app.dart';
import 'package:gestion_salon/data/db/app_database.dart';
import 'package:gestion_salon/services/backup_service.dart';
import 'package:gestion_salon/services/brand_icon.dart';
import 'package:gestion_salon/services/notification_service.dart';
import 'package:gestion_salon/services/updater.dart';
import 'package:gestion_salon/services/whatsapp_gateway.dart';
import 'package:gestion_salon/state/appointments_controller.dart';
import 'package:gestion_salon/state/catalog_controller.dart';
import 'package:gestion_salon/state/clients_controller.dart';
import 'package:gestion_salon/state/dashboard_controller.dart';
import 'package:gestion_salon/state/link_controllers.dart';
import 'package:gestion_salon/state/movements_controller.dart';
import 'package:gestion_salon/state/settings_controller.dart';
import 'package:gestion_salon/state/update_controller.dart';
import 'package:gestion_salon/state/whatsapp_controller.dart';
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

/// A WhatsApp account that records what it is asked to do.
class FakeWhatsApp implements WhatsAppGateway {
  FakeWhatsApp({this.account});

  /// The linked number with country code.
  String? account;
  WhatsAppError? connectError;
  WhatsAppError? linkError;

  /// Errors by phone number.
  final Map<String, WhatsAppError> sendErrors = {};

  /// What the user does in the app while a message is going out.
  Future<void> Function()? whileSending;

  final List<({String phone, String text, String id})> sent = [];
  final List<String> opened = [];
  final List<DateTime?> alarms = [];
  int connections = 0;
  int disconnections = 0;
  int sendNowCalls = 0;
  String? requestedPhone;

  /// Completed by the test when the user types the code.
  Completer<void> typed = Completer<void>();
  int _ids = 0;

  @override
  Future<String?> linkedPhone() async => account;

  @override
  Future<String> requestCode(String phone) async {
    if (linkError != null) throw WhatsAppException(linkError!);
    requestedPhone = phone;
    return 'ABCD-1234';
  }

  @override
  Future<void> waitLinked() async {
    await typed.future;
    account = requestedPhone;
  }

  @override
  Future<void> cancelLinking() async => typed
      .completeError(const WhatsAppException(WhatsAppError.notLinked));

  @override
  Future<void> unlink() async => account = null;

  @override
  Future<void> connect() async {
    connections++;
    if (connectError != null) throw WhatsAppException(connectError!);
  }

  @override
  Future<String> newMessageId() async => 'ID${++_ids}';

  @override
  Future<void> send({
    required String phone,
    required String text,
    required String id,
  }) async {
    final meanwhile = whileSending;
    whileSending = null;
    await meanwhile?.call();
    final error = sendErrors[phone];
    if (error != null) throw WhatsAppException(error);
    sent.add((phone: phone, text: text, id: id));
  }

  @override
  Future<void> disconnect() async => disconnections++;

  @override
  Future<void> scheduleNext(DateTime? time) async => alarms.add(time);

  @override
  Future<void> sendNow() async => sendNowCalls++;

  @override
  Future<bool> openChat({required String phone, required String text}) async {
    opened.add('$phone: $text');
    return true;
  }

  /// Called by the test when the worker changes something.
  void Function() changed = () {};

  @override
  void onChanged(void Function() callback) => changed = callback;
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
  AppHarness._(BackupService? backup, Updater? updater, this.gateway)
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
        clients = ClientsController(),
        whatsApp = WhatsAppController(gateway);

  final SettingsController settings;
  final UpdateController updates;
  final DashboardController dashboard;
  final MovementsController movements;
  final CatalogController catalogs;
  final AppointmentsController appointments;
  final ClientsController clients;
  final FakeWhatsApp gateway;
  final WhatsAppController whatsApp;

  static Future<AppHarness> create({
    BackupService? backup,
    Updater? updater,
    FakeWhatsApp? gateway,
  }) async {
    await initializeDateFormatting('es');
    SharedPreferences.setMockInitialValues({});
    return AppHarness._(backup, updater, gateway ?? FakeWhatsApp());
  }

  /// Loads everything and links the controllers, like `main()` does.
  Future<void> refreshAll() async {
    await settings.load();
    await catalogs.refresh();
    await movements.refresh();
    await clients.refresh();
    await appointments.refresh();
    await dashboard.refresh();
    await whatsApp.refresh();
    if (_linked) return;
    _linked = true;
    linkControllers(
      dashboard: dashboard,
      movements: movements,
      clients: clients,
      catalogs: catalogs,
      appointments: appointments,
      whatsApp: whatsApp,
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
        whatsApp: whatsApp,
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
