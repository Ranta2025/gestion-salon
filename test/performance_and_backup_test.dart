import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/data/db/app_database.dart';
import 'package:gestion_salon/data/models/models.dart';
import 'package:gestion_salon/data/repositories/appointment_repository.dart';
import 'package:gestion_salon/data/repositories/client_repository.dart';
import 'package:gestion_salon/data/repositories/movement_repository.dart';
import 'package:gestion_salon/services/backup_service.dart';
import 'package:gestion_salon/services/export_service.dart';
import 'package:gestion_salon/state/appointments_controller.dart';
import 'package:gestion_salon/state/movements_controller.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized(); // the PDF loads its fonts
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('es');
  });

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await AppDatabase.createSchemaForTest(db);
    AppDatabase.debugSetDatabase(db);
  });

  tearDown(() => db.close());

  Movement movement(int i, {bool income = true}) => Movement(
        type: income ? MovementType.income : MovementType.expense,
        amount: 10,
        date: DateTime(2026, 1, 1).add(Duration(hours: i)),
        note: 'Nota $i',
        createdAt: DateTime(2026),
      );

  Future<void> seedMovements(int incomes, int expenses) async {
    final batch = db.batch();
    for (var i = 0; i < incomes + expenses; i++) {
      batch.insert('movements', movement(i, income: i < incomes).toMap());
    }
    await batch.commit(noResult: true);
  }

  group('MovementsController', () {
    test('totals cover every movement, not only the loaded page', () async {
      await seedMovements(620, 30);
      final controller = MovementsController();
      await controller.refresh();

      expect(controller.movements, hasLength(MovementsController.pageSize));
      expect(controller.hasMore, isTrue);
      expect(controller.summary.totals.income, 6200);
      expect(controller.summary.totals.expense, 300);
    });

    test('loadMore walks the whole list once, in order', () async {
      await seedMovements(250, 0);
      final controller = MovementsController();
      await controller.refresh();
      while (controller.hasMore) {
        await controller.loadMore();
      }

      final ids = controller.movements.map((m) => m.id!).toList();
      expect(ids.toSet(), hasLength(250));
      expect(ids, List.generate(250, (i) => 250 - i));
    });

    test('a filter change wins over a slower request before it', () async {
      await seedMovements(120, 5);
      final controller = MovementsController();
      final first = controller.refresh();
      final second = controller.setFilter(
        const MovementFilter(type: MovementType.expense),
      );
      await Future.wait([first, second]);

      expect(controller.movements, hasLength(5));
      expect(controller.summary.totals.income, 0);
      expect(controller.loading, isFalse);
    });

    test('refresh keeps the pages already loaded', () async {
      await seedMovements(250, 0);
      final controller = MovementsController();
      await controller.refresh();
      await controller.loadMore();
      await controller.delete(controller.movements.last.id!);

      expect(controller.movements.length, greaterThanOrEqualTo(199));
      expect(controller.summary.totals.income, 2490);
    });
  });

  test('appointment history loads page by page', () async {
    final clientId = await ClientRepository()
        .insert(Client(name: 'Ana', createdAt: DateTime(2026)));
    final batch = db.batch();
    for (var i = 0; i < 120; i++) {
      batch.insert(
        'appointments',
        Appointment(
          clientId: clientId,
          dateTime: DateTime(2020).add(Duration(days: i)),
          status: AppointmentStatus.completed,
          createdAt: DateTime(2020),
        ).toMap(),
      );
    }
    await batch.commit(noResult: true);

    final controller = AppointmentsController();
    await controller.refresh();
    expect(controller.history, hasLength(AppointmentsController.pageSize));
    while (controller.hasMoreHistory) {
      await controller.loadMoreHistory();
    }
    expect(controller.history.map((a) => a.id).toSet(), hasLength(120));
  });

  group('BackupService', () {
    test('a round trip keeps clients, movements and appointments', () async {
      final clientId = await ClientRepository()
          .insert(Client(name: 'Ana', createdAt: DateTime(2026)));
      await MovementRepository().insert(movement(1));
      await AppointmentRepository().insert(
        Appointment(
          clientId: clientId,
          dateTime: DateTime(2030, 5, 4, 10),
          description: 'Corte',
          createdAt: DateTime(2026),
        ),
      );

      final backup = await BackupService().buildBackup();
      await db.delete('appointments');
      await db.delete('movements');
      await db.delete('clients');
      await BackupService().restoreBackup(backup);

      final appointments = await AppointmentRepository().all();
      expect(appointments.single.clientName, 'Ana');
      expect(appointments.single.description, 'Corte');
      expect(await MovementRepository().query(), hasLength(1));
    });

    test('a backup made before appointments existed still restores', () async {
      await MovementRepository().insert(movement(1));
      final old = jsonDecode(await BackupService().buildBackup())
          as Map<String, Object?>;
      (old['tables']! as Map<String, Object?>).remove('appointments');

      await BackupService().restoreBackup(jsonEncode(old));
      expect(await MovementRepository().query(), hasLength(1));
      expect(await AppointmentRepository().all(), isEmpty);
    });

    test('an invalid file leaves the data untouched', () async {
      await MovementRepository().insert(movement(1));
      await expectLater(
        BackupService().restoreBackup('{"format":"other"}'),
        throwsFormatException,
      );
      expect(await MovementRepository().query(), hasLength(1));
    });
  });

  test('a report with thousands of movements exports to PDF', () async {
    final bytes = await ExportService().buildPdf(
      periodLabel: '2026',
      totals: const Totals(income: 10, expense: 0),
      movements: [for (var i = 0; i < 1500; i++) movement(i)],
    );
    expect(bytes, isNotEmpty);
  });

  test('upgrading a version 3 database keeps its data', () async {
    await seedMovements(3, 0);
    for (final index in [
      'idx_movements_date_totals',
      'idx_movements_month_totals',
      'idx_movements_employee',
    ]) {
      await db.execute('DROP INDEX $index');
    }
    await db.execute('CREATE INDEX idx_movements_date ON movements(date)');

    await AppDatabase.upgradeSchemaForTest(db, 3);

    final indexes = (await db.query('sqlite_master', where: "type = 'index'"))
        .map((row) => row['name']);
    expect(indexes, contains('idx_movements_month_totals'));
    expect(indexes, isNot(contains('idx_movements_date')));
    expect(await MovementRepository().query(), hasLength(3));
  });
}
