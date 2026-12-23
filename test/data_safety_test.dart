import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/data/db/app_database.dart';
import 'package:gestion_salon/data/models/models.dart';
import 'package:gestion_salon/data/repositories/appointment_repository.dart';
import 'package:gestion_salon/data/repositories/catalog_repository.dart';
import 'package:gestion_salon/data/repositories/client_repository.dart';
import 'package:gestion_salon/data/repositories/finance_repository.dart';
import 'package:gestion_salon/data/repositories/movement_repository.dart';
import 'package:gestion_salon/services/backup_service.dart';
import 'package:gestion_salon/services/export_service.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/harness.dart';

/// Nothing the user recorded may be lost or silently changed: backups,
/// migrations, deletions and reads from the salon.
void main() {
  late Database db;
  final clients = ClientRepository();
  final appointments = AppointmentRepository();
  final movements = MovementRepository();
  final backup = BackupService();

  setUp(() async => db = await openTestDatabase());
  tearDown(() => db.close());

  Future<int> addClient(String name, {String? phone}) => clients.insert(
        Client(name: name, phone: phone, createdAt: DateTime(2026)),
      );
  Future<int> addAppointment(int clientId) => appointments.insert(
        Appointment(
          clientId: clientId,
          dateTime: DateTime(2027, 3, 1, 10),
          createdAt: DateTime(2026),
        ),
      );
  Future<int> addIncome(double amount, {DateTime? date}) => movements.insert(
        Movement(
          type: MovementType.income,
          amount: amount,
          date: date ?? DateTime.now(),
          serviceId: 1,
          createdAt: DateTime.now(),
        ),
      );

  group('backup', () {
    test('round-trips every table, appointments included', () async {
      final ana = await addClient('Ana', phone: '555');
      await addAppointment(ana);
      await addIncome(120);
      final file = await backup.buildBackup();

      await db.delete('appointments');
      await db.delete('movements');
      await db.delete('clients');
      final summary = await backup.restoreBackup(file);

      final restored = await appointments.all();
      expect(restored.single.clientName, 'Ana');
      expect((await movements.query()).single.amount, 120);
      expect(summary, contains('1 citas'));
    });

    test('a file from before appointments keeps the current ones linked',
        () async {
      final old = jsonDecode(await backup.buildBackup()) as Map;
      (old['tables'] as Map).remove('appointments');
      (old['tables'] as Map)['clients'] = [
        {'id': 1, 'name': 'Bea', 'created_at': '2025-01-01 00:00:00'},
        {'id': 2, 'name': 'Ana', 'created_at': '2026-01-01 00:00:00'},
      ];
      final ana = await addClient('Ana'); // id 1, Bea's id in the file
      final caro = await clients.insert(
        Client(name: 'Caro', createdAt: DateTime(2026, 3)),
      ); // id 2, not in the file
      await addAppointment(ana);
      await addAppointment(caro);

      await backup.restoreBackup(jsonEncode(old));

      expect(
        (await appointments.all()).map((a) => a.clientName),
        unorderedEquals(['Ana', 'Caro']),
      );
      expect(await clients.search(''), hasLength(3));
    });

    test('an old file does not duplicate a client edited after it', () async {
      final ana = await addClient('Ana', phone: '111');
      final rita = await clients.insert(
        Client(
          name: 'Rita',
          phone: '1',
          remoteId: 'r7',
          createdAt: DateTime(2026, 2),
        ),
      );
      final old = jsonDecode(await backup.buildBackup()) as Map;
      (old['tables'] as Map).remove('appointments');
      await addAppointment(ana);
      await addAppointment(rita);
      await db.update('clients', {'phone': '222'});
      await db.update(
        'clients',
        {'name': 'Anita'},
        where: 'id = ?',
        whereArgs: [ana],
      );

      await backup.restoreBackup(jsonEncode(old));

      expect(await clients.search(''), hasLength(2));
      expect(
        (await appointments.all()).map((a) => a.clientId),
        unorderedEquals([ana, rita]),
      );
    });

    test('namesakes from the salon keep their own appointments', () async {
      Future<int> addAna(String remoteId) => clients.insert(
            Client(
              name: 'Ana',
              remoteId: remoteId,
              createdAt: DateTime(2026),
            ),
          );
      final first = await addAna('r1');
      final second = await addAna('r2');
      final old = jsonDecode(await backup.buildBackup()) as Map;
      final tables = old['tables'] as Map..remove('appointments');
      // Another phone gave them other ids.
      for (final row in tables['clients'] as List) {
        (row as Map)['id'] = (row['id'] as int) + 10;
      }
      await addAppointment(first);
      await addAppointment(second);

      await backup.restoreBackup(jsonEncode(old));

      expect(await clients.search(''), hasLength(2));
      expect(
        (await appointments.all()).map((a) => a.clientId),
        unorderedEquals([first + 10, second + 10]),
      );
    });

    test('a namesake without phone added later is another person', () async {
      final old = jsonDecode(await backup.buildBackup()) as Map;
      final tables = old['tables'] as Map..remove('appointments');
      tables['clients'] = [
        {'id': 5, 'name': 'Ana', 'created_at': '2025-01-01 00:00:00'},
      ];
      await addAppointment(await addClient('Ana'));

      await backup.restoreBackup(jsonEncode(old));

      expect(await clients.search(''), hasLength(2));
      expect((await appointments.all()).single.clientId, isNot(5));
    });

    test('a file with unreadable or repeated rows changes nothing', () async {
      final ana = await addClient('Ana');
      await addAppointment(ana);
      await addIncome(50);
      final good = await backup.buildBackup();

      Future<void> rejects(String table, Map<String, Object?> changes) async {
        final file = jsonDecode(good) as Map;
        final rows = (file['tables'] as Map)[table] as List;
        rows.add({...rows.first as Map, 'id': 99, ...changes});
        await expectLater(
          backup.restoreBackup(jsonEncode(file)),
          throwsFormatException,
          reason: '$table $changes',
        );
      }

      await rejects('movements', {'amount': 'abc'});
      await rejects('movements', {'amount': -1});
      await rejects('movements', {'date': 'x'});
      await rejects('clients', {'created_at': 'x'});
      await rejects('clients', {'id': ana});
      await rejects('appointments', {'status': 'x'});
      await rejects('services', {'unknown_column': 1});

      expect(await backup.buildBackup(), contains('"name":"Ana"'));
      expect((await movements.query()).single.amount, 50);
      expect(await appointments.all(), hasLength(1));
    });

    test('an invalid file changes nothing', () async {
      await addClient('Ana');
      final broken = jsonDecode(await backup.buildBackup()) as Map;
      (broken['tables'] as Map)['movements'] = ['not a row'];

      for (final raw in ['no json', '[]', '{}', jsonEncode(broken)]) {
        await expectLater(backup.restoreBackup(raw), throwsFormatException);
      }
      expect(await clients.search(''), hasLength(1));
    });

    test('a row the schema rejects rolls everything back', () async {
      await addClient('Ana');
      final broken = jsonDecode(await backup.buildBackup()) as Map;
      (broken['tables'] as Map)['movements'] = [
        {'type': 'income', 'amount': -1, 'date': 'x', 'created_at': 'x'},
      ];
      await expectLater(backup.restoreBackup(jsonEncode(broken)), throwsA(anything));
      expect(await clients.search(''), hasLength(1));
    });
  });

  // Two builds called their schema version 4: one had remote_id and the other
  // the new indexes.
  for (final (build, missingColumns, missingIndexes) in [
    ('the salon login', ['pending_sync'], true),
    ('the merged redesign', ['pending_sync', 'remote_id'], false),
  ]) {
    test('upgrades the version 4 of $build without losing data', () async {
      final ana = await addClient('Ana', phone: '555');
      await addAppointment(ana);
      await addIncome(70);
      for (final column in missingColumns) {
        await db.execute('ALTER TABLE clients DROP COLUMN $column');
      }
      if (missingIndexes) {
        for (final name in ['date_totals', 'month_totals', 'employee']) {
          await db.execute('DROP INDEX idx_movements_$name');
        }
        await db.execute('CREATE INDEX idx_movements_date ON movements(date)');
      }

      await AppDatabase.upgradeSchemaForTest(db, 4);

      final client = (await clients.byId(ana))!;
      expect((client.name, client.phone), ('Ana', '555'));
      expect(client.remoteId, isNull);
      expect(client.pendingSync, isFalse);
      expect((await movements.query()).single.amount, 70);
      expect((await appointments.all()).single.clientName, 'Ana');
      final indexes = [
        for (final row in await db.query(
          'sqlite_master',
          where: "type = 'index'",
        ))
          row['name'],
      ];
      expect(
        indexes,
        containsAll([
          'idx_movements_date_totals',
          'idx_movements_month_totals',
          'idx_movements_employee',
        ]),
      );
      expect(indexes, isNot(contains('idx_movements_date')));
    });
  }

  group('clients from the salon', () {
    Future<AppHarness> harness() => AppHarness.create(
          server: (_) async => http.Response(
            '{"clients":[{"id":7,"name":"Ana","phone":"555"},'
            '{"name":"Sin id"}]}',
            200,
          ),
        );

    test('an edit on the phone survives the next read', () async {
      final h = await harness();
      await h.clients.refresh();
      final ana = h.clients.all.single;
      expect(ana.remoteId, '7');

      await h.clients.update(
        Client(
          id: ana.id,
          remoteId: ana.remoteId,
          name: 'Ana',
          phone: '999',
          createdAt: ana.createdAt,
        ),
      );
      await h.clients.refresh();

      expect(h.clients.all.single.phone, '999');
    });

    test('searching narrows the list but not the pickers', () async {
      final h = await harness();
      await h.clients.refresh();
      await h.clients.search('zzz');
      expect(h.clients.clients, isEmpty);
      expect(h.clients.all, hasLength(1));
    });
  });

  group('catalogs', () {
    test('a used service is deactivated, an unused one is deleted', () async {
      await addIncome(10);
      final catalogs = CatalogRepository();
      await catalogs.deleteService(1);
      await catalogs.deleteService(2);

      final all = await catalogs.services(activeOnly: false);
      expect(all.where((s) => s.id == 1).single.active, isFalse);
      expect(all.where((s) => s.id == 2), isEmpty);
    });

    test('a repeated name is reported as such', () async {
      await expectLater(
        CatalogRepository().upsertService(const ServiceItem(name: 'Corte')),
        throwsA(isA<DuplicateNameException>()),
      );
    });
  });

  test('completing an appointment twice charges once', () async {
    final h = await AppHarness.create();
    final id = await addAppointment(await addClient('Ana'));
    await Future.wait([
      h.appointments.complete(id, amountCharged: 50),
      h.appointments.complete(id, amountCharged: 50),
    ]);
    await h.appointments.complete(id, amountCharged: 50);
    expect(await movements.query(), hasLength(1));
  });

  test('deleting a movement updates the dashboard', () async {
    final h = await AppHarness.create();
    final id = await addIncome(80);
    await h.refreshAll();
    expect(h.dashboard.totals.income, 80);

    await h.movements.delete(id);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(h.dashboard.totals.income, 0);
  });

  test('closing the day again can read the previous note', () async {
    final finance = FinanceRepository();
    final day = DateTime(2026, 5, 2);
    expect(await finance.closeForDay(day), isNull);
    await finance.closeDay(day, note: 'Faltaron 5');
    expect((await finance.closeForDay(day))!.note, 'Faltaron 5');
  });

  test('the CSV starts with the mark Excel needs to read accents', () {
    final csv = ExportService().buildCsv(const []);
    expect(utf8.encode(csv).take(3), [0xEF, 0xBB, 0xBF]);
  });
}
