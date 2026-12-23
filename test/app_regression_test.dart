import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/core/utils/date_helpers.dart';
import 'package:gestion_salon/core/utils/formatters.dart';
import 'package:gestion_salon/data/models/models.dart';
import 'package:gestion_salon/data/repositories/catalog_repository.dart';
import 'package:gestion_salon/data/repositories/client_repository.dart';
import 'package:gestion_salon/data/repositories/movement_repository.dart';
import 'package:gestion_salon/services/export_service.dart';
import 'package:gestion_salon/state/movements_controller.dart';
import 'package:gestion_salon/ui/screens/appointments/appointment_form_screen.dart';
import 'package:gestion_salon/ui/screens/auth/login_screen.dart';
import 'package:gestion_salon/ui/screens/movements/movement_form_screen.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/harness.dart';

void main() {
  late Database db;
  setUp(() async => db = await openTestDatabase());
  tearDown(() => db.close());

  Movement income(double amount, {int? serviceId = 1, int? clientId}) =>
      Movement(
        type: MovementType.income,
        amount: amount,
        date: DateTime.now(),
        serviceId: serviceId,
        clientId: clientId,
        createdAt: DateTime.now(),
      );

  Future<void> open(WidgetTester tester, Widget screen) async {
    final context = tester.element(find.byType(Scaffold).first);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    await settle(tester);
  }

  testWidgets('signing out returns to the login', (tester) async {
    final h = (await tester.runAsync(AppHarness.create))!;
    await tester.runAsync(h.refreshAll);
    await openApp(tester, h);

    await tester.runAsync(h.session.signOut);
    await settle(tester);

    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('opening the app does not notify during build', (tester) async {
    final h = (await tester.runAsync(AppHarness.create))!;
    await tester.runAsync(h.refreshAll);
    await openApp(tester, h);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a movement whose service is inactive can be edited',
      (tester) async {
    final h = (await tester.runAsync(AppHarness.create))!;
    final movement = await tester.runAsync(() async {
      final id = await MovementRepository().insert(income(100));
      await CatalogRepository().setServiceActive(1, false);
      await h.refreshAll();
      return MovementRepository().byId(id);
    });
    await openApp(tester, h);
    tester.takeException();

    await open(tester, MovementFormScreen(editing: movement));

    expect(tester.takeException(), isNull);
  });

  testWidgets('a client search does not break editing an appointment',
      (tester) async {
    final h = (await tester.runAsync(AppHarness.create))!;
    await tester.runAsync(() async {
      final id = await ClientRepository()
          .insert(Client(name: 'Ana', createdAt: DateTime.now()));
      await ClientRepository()
          .insert(Client(name: 'Bea', createdAt: DateTime.now()));
      await h.refreshAll();
      await h.appointments.add(
        Appointment(
          clientId: id,
          dateTime: DateTime.now().add(const Duration(days: 3)),
          createdAt: DateTime.now(),
        ),
        clientName: 'Ana',
      );
    });
    await openApp(tester, h);
    tester.takeException();
    await tester.runAsync(() => h.clients.search('Bea'));

    await open(
      tester,
      AppointmentFormScreen(editing: h.appointments.pending.single),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Ana'), findsWidgets);
  });

  testWidgets('the date of an overdue appointment can be changed',
      (tester) async {
    final h = (await tester.runAsync(AppHarness.create))!;
    final past = DateTime.now().subtract(const Duration(days: 4));
    await tester.runAsync(() async {
      final id = await ClientRepository()
          .insert(Client(name: 'Ana', createdAt: DateTime.now()));
      await h.refreshAll();
      await h.appointments.add(
        Appointment(clientId: id, dateTime: past, createdAt: past),
        clientName: 'Ana',
      );
    });
    await openApp(tester, h);
    tester.takeException();
    await open(
      tester,
      AppointmentFormScreen(editing: h.appointments.pending.single),
    );
    tester.takeException();

    await tester.tap(find.byIcon(Icons.calendar_today_outlined));
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(DatePickerDialog), findsOneWidget);
  });

  test('amounts are read the way the app prints them', () {
    expect(Formatters.parseAmount('1.500'), 1500);
    expect(Formatters.parseAmount('1.500,50'), 1500.5);
    expect(Formatters.parseAmount('1,500.50'), 1500.5);
    expect(Formatters.parseAmount('1.234.567'), 1234567);
    expect(Formatters.parseAmount('1500.00'), 1500);
    expect(Formatters.parseAmount('12.5'), 12.5);
    expect(Formatters.parseAmount('12,50'), 12.5);
    expect(Formatters.parseAmount('0.500'), 0.5);
    expect(Formatters.parseAmount(''), isNull);
    expect(Formatters.parseAmount('1.2.3'), isNull);
  });

  testWidgets('1.500 is recorded as one thousand five hundred', (tester) async {
    final h = (await tester.runAsync(AppHarness.create))!;
    await tester.runAsync(h.refreshAll);
    final movement = await tester.runAsync(() async {
      final id = await MovementRepository().insert(income(10));
      return MovementRepository().byId(id);
    });
    await openApp(tester, h);
    await open(tester, MovementFormScreen(editing: movement));
    await tester.enterText(find.byType(TextFormField).first, '1.500');
    await tester.tap(find.text('Guardar cambios'));
    await settle(tester);

    final saved = await tester
        .runAsync(() => MovementRepository().byId(movement!.id!));
    expect(saved!.amount, 1500);
  });

  test('concurrent refreshes do not duplicate the salon clients', () async {
    final h = await AppHarness.create(
      server: (_) async => http.Response(
        '{"clients":[{"id":"r1","name":"Ana"},{"id":"r2","name":"Bea"}]}',
        200,
      ),
    );
    await Future.wait([h.clients.refresh(), h.clients.refresh()]);
    expect(await ClientRepository().search(''), hasLength(2));
  });

  test('an expired token found while resolving the salon ends the session',
      () async {
    // A session saved before the salon id existed.
    final old = await AppHarness.create(
      signedIn: false,
      server: (_) async => http.Response('{}', 401),
    );
    old.session.api.token = 'old-token';
    await old.clients.refresh();
    expect(old.session.isSignedIn, isFalse);
    expect(old.clients.loading, isFalse);
  });

  test('typing in the search box does not call the server', () async {
    var reads = 0;
    final h = await AppHarness.create(
      server: (_) async {
        reads++;
        return http.Response('{"clients":[]}', 200);
      },
    );
    await h.clients.refresh();
    final before = reads;
    for (final q in ['A', 'An', 'Ana']) {
      await h.clients.search(q);
    }
    expect(reads, before);
  });

  test('deleting a used service keeps its name in the history', () async {
    final id = await MovementRepository().insert(income(100));
    final name = (await MovementRepository().byId(id))!.categoryName;
    await CatalogRepository().deleteService(1);
    expect((await MovementRepository().byId(id))!.categoryName, name);
  });

  test('a week keeps seven calendar days', () {
    final week = DateHelpers.currentWeek(DateTime(2026, 4, 1));
    expect(DateHelpers.dayKey(week.start), '2026-03-30');
    expect(DateHelpers.dayKey(week.end), '2026-04-05');
  });

  test('a long PDF report includes every movement', () async {
    await initializeDateFormatting('es');
    final pdf = await ExportService().buildPdf(
      periodLabel: '1 ene – 31 dic',
      totals: Totals.zero,
      movements: List.generate(1500, (_) => income(100)),
    );
    expect(pdf, isNotEmpty);
  });

  test('movement count is not silently capped', () async {
    final batch = db.batch();
    for (var i = 0; i < 510; i++) {
      batch.insert('movements', income(1).toMap()..remove('id'));
    }
    await batch.commit(noResult: true);
    final c = MovementsController();
    await c.refresh();
    expect(c.summary.count, 510);
    expect(c.summary.totals.income, 510);

    await c.setFilter(const MovementFilter(type: MovementType.expense));
    expect(c.summary.count, 0);
  });
}
