import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/core/utils/date_helpers.dart';
import 'package:gestion_salon/core/utils/formatters.dart';
import 'package:gestion_salon/data/models/models.dart';
import 'package:gestion_salon/data/repositories/client_repository.dart';
import 'package:gestion_salon/data/repositories/movement_repository.dart';
import 'package:gestion_salon/services/backup_service.dart';
import 'package:gestion_salon/ui/screens/auth/login_screen.dart';
import 'package:gestion_salon/ui/screens/clients/client_detail_screen.dart';
import 'package:gestion_salon/ui/widgets/movement_tile.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/harness.dart';

/// Restores [content] as if the user had picked that file.
class _PickedBackup extends BackupService {
  String content = '';

  @override
  Future<String?> importBackup() => restoreBackup(content);
}

/// The daily paths through the real screens.
void main() {
  late Database db;
  setUp(() async => db = await openTestDatabase());
  tearDown(() async {
    Formatters.currencySymbol = r'$';
    await db.close();
  });

  Future<AppHarness> start(
    WidgetTester tester, {
    Future<void> Function(AppHarness)? seed,
    Future<http.Response> Function(http.Request)? server,
    BackupService? backup,
  }) async {
    final h = (await tester.runAsync(
      () => AppHarness.create(server: server, backup: backup),
    ))!;
    await tester.runAsync(() async {
      await seed?.call(h);
      await h.refreshAll();
    });
    await openApp(tester, h);
    return h;
  }

  Future<int> addClient(String name) =>
      ClientRepository().insert(Client(name: name, createdAt: DateTime.now()));

  Future<int> addIncome(double amount) => MovementRepository().insert(
        Movement(
          type: MovementType.income,
          amount: amount,
          date: DateTime.now(),
          serviceId: 1,
          createdAt: DateTime.now(),
        ),
      );

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await settle(tester);
  }

  testWidgets('recording an income updates Inicio', (tester) async {
    final h = await start(tester);

    await tester.tap(find.byTooltip('Agregar movimiento'));
    await settle(tester);
    await tapText(tester, 'Ingreso');
    // Nothing filled in: explains what is missing instead of saving.
    await tapText(tester, 'Guardar ingreso');
    expect(find.text('Ingresá un monto mayor a cero'), findsOneWidget);
    expect(find.text('Elegí un servicio'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '1.500,50');
    await tester.pump();
    expect(find.text(r'$1.500,50'), findsOneWidget);
    await tapText(tester, 'Servicio');
    await tapText(tester, 'Corte');
    await tapText(tester, 'Guardar ingreso');

    expect(h.dashboard.totals.income, 1500.5);
    expect(find.text(r'$1.500,50'), findsWidgets);
  });

  testWidgets('swiping a movement away asks, deletes and updates the totals',
      (tester) async {
    final h = await start(
      tester,
      seed: (_) async {
        await addIncome(100);
        await addIncome(30);
      },
    );
    await tapText(tester, 'Movimientos');
    expect(find.byType(MovementTile), findsNWidgets(2));

    await tester.drag(find.byType(MovementTile).first, const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tapText(tester, 'Eliminar');
    await settle(tester);
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(MovementTile), findsOneWidget);
    expect(h.movements.summary.totals.income, 100);
    expect(h.dashboard.totals.income, 100);
  });

  testWidgets('charging a pending appointment moves it to the history',
      (tester) async {
    final h = await start(
      tester,
      seed: (h) async {
        final id = await addClient('Ana');
        await h.appointments.add(
          Appointment(
            clientId: id,
            dateTime: DateTime.now().subtract(const Duration(days: 1)),
            createdAt: DateTime.now(),
          ),
          clientName: 'Ana',
        );
      },
    );
    await tapText(tester, 'Citas');
    expect(find.text('Pendientes (1)'), findsOneWidget);

    await tapText(tester, 'Cobrar');
    await tester.enterText(find.byType(TextFormField), '800');
    await tapText(tester, 'Guardar');

    expect(find.text('Pendientes (0)'), findsOneWidget);
    expect(h.appointments.history, hasLength(1));
    expect(h.movements.movements.single.amount, 800);
  });

  testWidgets('a session that expires on a client record returns to the login',
      (tester) async {
    final h = await start(tester, seed: (_) => addClient('Ana'));
    await tapText(tester, 'Clientes');
    await tapText(tester, 'Ana');
    expect(find.byType(ClientDetailScreen), findsOneWidget);

    h.session.expireSession();
    await settle(tester);
    await tester.pumpAndSettle();

    expect(find.byType(ClientDetailScreen), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('without connection the clients screen says so', (tester) async {
    await start(
      tester,
      seed: (_) => addClient('Ana'),
      server: (_) async => throw http.ClientException('offline'),
    );
    await tapText(tester, 'Clientes');

    expect(find.text('Ana'), findsOneWidget);
    expect(find.textContaining('Sin conexión con el salón'), findsOneWidget);
  });

  testWidgets('changing the currency repaints the tabs already open',
      (tester) async {
    final h = await start(tester, seed: (_) => addIncome(100));
    expect(find.text(r'$100,00'), findsWidgets);

    await tester.runAsync(() => h.settings.setCurrency('€'));
    await settle(tester);

    expect(find.text(r'$100,00'), findsNothing);
    expect(find.text('€100,00'), findsWidgets);
  });

  testWidgets('restoring a backup reloads every screen', (tester) async {
    final backup = _PickedBackup();
    final h = await start(
      tester,
      backup: backup,
      seed: (h) async {
        final id = await addClient('Ana');
        await addIncome(100);
        await h.appointments.add(
          Appointment(
            clientId: id,
            dateTime: DateTime.now().add(const Duration(days: 2)),
            createdAt: DateTime.now(),
          ),
          clientName: 'Ana',
        );
        backup.content = await backup.buildBackup();
        await ClientRepository().delete(id);
        await db.delete('movements');
        await db.delete('appointments');
      },
    );
    expect(h.dashboard.totals.income, 0);

    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Restaurar un respaldo');
    await tapText(tester, 'Elegir archivo');
    await settle(tester);

    expect(find.textContaining('Datos restaurados'), findsOneWidget);
    expect(h.dashboard.totals.income, 100);
    expect(h.movements.movements, hasLength(1));
    expect(h.clients.all.single.name, 'Ana');
    expect(h.appointments.pending.single.clientName, 'Ana');
  });

  testWidgets('a cash close that fails says so inside the sheet',
      (tester) async {
    await start(tester, seed: (_) => addIncome(100));
    await tester.ensureVisible(find.text('Cerrar la caja de hoy'));
    await tapText(tester, 'Cerrar la caja de hoy');
    await tester.runAsync(
      () => db.execute('ALTER TABLE cash_closes RENAME TO broken'),
    );

    await tapText(tester, 'Confirmar cierre');

    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.textContaining('No se pudo cerrar la caja'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the list of cash closes can be retried', (tester) async {
    await start(tester);
    await tester.runAsync(
      () => db.execute('ALTER TABLE cash_closes RENAME TO broken'),
    );
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Cierres de caja');
    expect(find.text('No se pudieron leer los cierres'), findsOneWidget);
    await tester.runAsync(
      () => db.execute('ALTER TABLE broken RENAME TO cash_closes'),
    );

    await tapText(tester, 'Reintentar');

    expect(find.textContaining('Todavía no hay cierres'), findsOneWidget);
  });

  testWidgets('the report includes what was added after opening it',
      (tester) async {
    final h = await start(tester);
    await tapText(tester, 'Reportes');
    expect(find.text('Movimientos (0)'), findsOneWidget);

    await tester.runAsync(
      () => h.movements.add(
        Movement(
          type: MovementType.income,
          amount: 10,
          date: DateTime.now(),
          serviceId: 1,
          createdAt: DateTime.now(),
        ),
      ),
    );
    await settle(tester);

    expect(find.text('Movimientos (1)'), findsOneWidget);
  });

  testWidgets('a client created from the picker is selected', (tester) async {
    await start(tester);
    await tapText(tester, 'Citas');
    await tester.tap(find.byTooltip('Agendar cita'));
    await settle(tester);
    await tapText(tester, 'Cliente');
    await tester.enterText(find.byType(TextField).last, 'Zoe');
    await settle(tester);
    await tapText(tester, 'Crear “Zoe”');
    await tapText(tester, 'Guardar');
    await tester.pumpAndSettle();

    expect(find.text('Agendar cita'), findsOneWidget);
    expect(find.text('Zoe'), findsOneWidget);
  });

  test('labels: negative money, days and ranges', () async {
    await initializeDateFormatting('es');
    expect(Formatters.money(-3690), r'-$3.690,00');
    final now = DateTime(2026, 12, 23, 9);
    String day(int offset) => DateHelpers.relativeDay(
          DateTime(2026, 12, 23 + offset, 23, 59),
          now: now,
        );
    expect([day(-1), day(0), day(1)], ['Ayer', 'Hoy', 'Mañana']);
    expect(day(5), 'Lun 28 dic');
    expect(day(20), 'Mar 12 ene 2027');
    expect(
      DateHelpers.rangeLabel(
        DateTimeRange(start: DateTime(2020, 5, 3), end: DateTime(2020, 5, 3)),
      ),
      '3 may 2020',
    );
  });
}
