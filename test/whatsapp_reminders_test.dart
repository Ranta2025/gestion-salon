import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/core/utils/reminder_rules.dart';
import 'package:gestion_salon/data/db/app_database.dart';
import 'package:gestion_salon/data/models/models.dart';
import 'package:gestion_salon/data/repositories/appointment_repository.dart';
import 'package:gestion_salon/data/repositories/client_repository.dart';
import 'package:gestion_salon/data/repositories/reminder_repository.dart';
import 'package:gestion_salon/services/backup_service.dart';
import 'package:gestion_salon/services/reminder_sender.dart';
import 'package:gestion_salon/services/whatsapp_gateway.dart';
import 'package:gestion_salon/state/appointments_controller.dart';
import 'package:gestion_salon/state/whatsapp_controller.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/harness.dart';

void main() {
  late Database db;
  late FakeWhatsApp gateway;
  late DateTime now;
  late List<WhatsAppError> warnings;
  final appointments = AppointmentRepository();
  final reminders = ReminderRepository();

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('es');
    SharedPreferences.setMockInitialValues({'whatsapp_phone': '51111111'});
    db = await openTestDatabase();
    gateway = FakeWhatsApp(account: '5351111111');
    warnings = [];
    now = DateTime(2027, 1, 13, 9);
  });

  tearDown(() => db.close());

  Future<bool> run({bool keepAlive = false}) => ReminderSender(
    gateway: gateway,
    warn: (error) async => warnings.add(error),
    wait: (time) async => now = now.add(time),
    now: () => now,
  ).run(keepAlive: keepAlive);

  Future<int> client(String name, String? phone) => ClientRepository().insert(
    Client(name: name, phone: phone, createdAt: DateTime(2027)),
  );

  Future<int> appointment(DateTime at, {String? phone = '52222222'}) async =>
      appointments.insert(
        Appointment(
          clientId: await client('Ana', phone),
          dateTime: at,
          createdAt: DateTime(2027),
        ),
      );

  group('rules', () {
    test('same time of day two days before, across months and years', () {
      expect(
        reminderTimeFor(DateTime(2027, 1, 15, 9)),
        DateTime(2027, 1, 13, 9),
      );
      expect(
        reminderTimeFor(DateTime(2027, 1, 1, 18, 30)),
        DateTime(2026, 12, 30, 18, 30),
      );
    });

    test('Cuban numbers however they were typed', () {
      for (final phone in [
        '52222222',
        '5222 2222',
        '+53 5222-2222',
        '5352222222',
        '005352222222',
      ]) {
        expect(cubanDigits(phone), '52222222', reason: phone);
      }
      for (final phone in [null, '', '5222', '+34 612 345 678', '(530) 555-1234', '522222223']) {
        expect(cubanDigits(phone), isNull, reason: '$phone');
      }
    });

    test('the template fills in name, date and time', () {
      expect(
        ReminderTemplate.render(
          ReminderTemplate.initial,
          name: 'Ana',
          dateTime: DateTime(2027, 1, 15, 9),
        ),
        'Holis, quiero confirmar tu cita del viernes 15 de enero a las 09:00',
      );
      expect(
        ReminderTemplate.render(
          '{NOMBRE} {nombre} {otro}',
          name: '{hora}',
          dateTime: now,
        ),
        '{hora} {hora} {otro}',
      );
    });
  });

  group('sending', () {
    test('it goes out at the exact time and only once', () async {
      await appointment(DateTime(2027, 1, 15, 9));

      now = DateTime(2027, 1, 13, 8, 59, 59);
      expect(await run(), isFalse);
      expect(gateway.sent, isEmpty);
      expect(gateway.connections, 0);
      expect(gateway.alarms.last, DateTime(2027, 1, 13, 9));

      now = DateTime(2027, 1, 13, 9);
      expect(await run(), isFalse);
      expect(gateway.sent.single.phone, '5352222222');
      expect(gateway.sent.single.text, contains('viernes 15 de enero'));
      expect(gateway.alarms.last, isNull);

      now = DateTime(2027, 1, 13, 10);
      expect(await run(), isFalse);
      expect(gateway.sent, hasLength(1));
      expect(gateway.disconnections, 3);
    });

    test('at the time of its own alarm it is always due', () async {
      await appointment(DateTime(2027, 1, 15, 9, 0, 51));
      now = DateTime(2027, 1, 13, 9);
      await run();
      expect(gateway.sent, isEmpty);
      now = gateway.alarms.last!;
      await run();
      expect(gateway.sent, hasLength(1));
    });

    test('an odd date never sets an alarm in the past', () async {
      final id = await appointment(DateTime(2027, 1, 15, 9));
      await db.update(
        'appointments',
        {'date_time': '2027-01-15T08:00:00.000'},
        where: 'id = ?',
        whereArgs: [id],
      );
      await run();
      expect(gateway.alarms.last, DateTime(2027, 1, 13, 9, 15));
    });

    test('without a connection it waits and goes out later', () async {
      final id = await appointment(DateTime(2027, 1, 15, 9));
      gateway.sendErrors['5352222222'] = WhatsAppError.offline;
      expect(await run(), isTrue);
      expect((await reminders.current())[id]!.status, ReminderStatus.sending);

      gateway.sendErrors.clear();
      gateway.connectError = WhatsAppError.offline;
      expect(await run(), isTrue);

      gateway.connectError = null;
      now = DateTime(2027, 1, 14, 20);
      expect(await run(), isFalse);
      // The same id as the attempt that may have reached the server.
      expect(gateway.sent.single.id, 'ID1');
      expect((await reminders.current())[id]!.status, ReminderStatus.sent);
      expect(warnings, isEmpty);
    });

    test('once the appointment starts it is no longer sent', () async {
      await appointment(DateTime(2027, 1, 13, 9));
      expect(await run(), isFalse);
      expect(gateway.sent, isEmpty);
    });

    test('cancelled, charged and without phone are left out', () async {
      final at = DateTime(2027, 1, 14);
      final cancelled = await appointment(at);
      final done = await appointment(at);
      await appointment(at, phone: null);
      await appointment(at, phone: '+34 612 345 678');
      await db.update(
        'appointments',
        {'status': 'cancelled'},
        where: 'id = ?',
        whereArgs: [cancelled],
      );
      await db.update(
        'appointments',
        {'status': 'completed'},
        where: 'id = ?',
        whereArgs: [done],
      );
      expect(await run(), isFalse);
      expect(gateway.sent, isEmpty);
      expect(gateway.connections, 0);
    });

    test('a moved appointment gets the reminder of its new date', () async {
      final id = await appointment(DateTime(2027, 1, 15, 9));
      await run();
      final moved = (await appointments.byId(id))!
          .copyWith(dateTime: DateTime(2027, 1, 20, 11));
      await appointments.update(moved);
      expect(await reminders.current(), isEmpty);

      await run();
      expect(gateway.sent, hasLength(1));
      expect(gateway.alarms.last, DateTime(2027, 1, 18, 11));

      now = DateTime(2027, 1, 18, 11);
      await run();
      expect(gateway.sent, hasLength(2));
      expect(gateway.sent.last.text, contains('miércoles 20 de enero'));
      expect(gateway.sent.last.id, isNot(gateway.sent.first.id));
    });

    test('a number without WhatsApp does not stop the others', () async {
      final bad = await appointment(DateTime(2027, 1, 14), phone: '53333333');
      final good = await appointment(DateTime(2027, 1, 15, 9));
      gateway.sendErrors['5353333333'] = WhatsAppError.noWhatsapp;
      expect(await run(), isFalse);
      final state = await reminders.current();
      expect(state[bad]!.status, ReminderStatus.failed);
      expect(state[good]!.status, ReminderStatus.sent);
    });

    test('a message WhatsApp refuses is given up after five times', () async {
      final id = await appointment(DateTime(2027, 1, 15, 9));
      gateway.sendErrors['5352222222'] = WhatsAppError.rejected;
      for (var i = 1; i < ReminderSender.maxAttempts; i++) {
        expect(await run(), isTrue, reason: 'attempt $i');
      }
      expect(await run(), isFalse);
      expect((await reminders.current())[id]!.status, ReminderStatus.failed);
    });

    test('a dropped account is told once and nothing is lost', () async {
      await appointment(DateTime(2027, 1, 15, 9));
      gateway.connectError = WhatsAppError.notLinked;
      expect(await run(), isFalse);
      expect(await run(), isFalse);
      expect(warnings, [WhatsAppError.notLinked]);

      gateway.connectError = null;
      expect(await run(), isFalse);
      expect(gateway.sent, hasLength(1));

      gateway.connectError = WhatsAppError.banned;
      expect(await run(keepAlive: true), isFalse);
      expect(warnings.last, WhatsAppError.banned);
    });

    test('changes made while sending are respected', () async {
      final controller =
          AppointmentsController(notificationService: SilentNotifications());
      final at = DateTime(2027, 1, 15, 8);
      await appointment(at);
      final given = await appointment(at.add(const Duration(minutes: 1)));
      final cancelled = await appointment(at.add(const Duration(minutes: 2)));
      final deleted = await appointment(at.add(const Duration(minutes: 3)));
      final other = await client('Bea', '53333333');
      gateway.whileSending = () async {
        await appointments.update(
          (await appointments.byId(given))!.copyWith(clientId: other),
        );
        await controller.cancel(cancelled);
        await controller.delete(deleted);
      };
      expect(await run(), isTrue);
      expect(gateway.sent, hasLength(1));
      expect(await run(), isFalse);
      expect(gateway.sent.map((m) => m.phone), ['5352222222', '5353333333']);
    });

    test('moved closer during its own message: no second one', () async {
      final controller =
          AppointmentsController(notificationService: SilentNotifications());
      final real = now = DateTime.now();
      final id = await appointment(real.add(const Duration(hours: 40)));
      gateway.whileSending = () async => controller.update(
            (await appointments.byId(id))!
                .copyWith(dateTime: real.add(const Duration(hours: 30))),
            clientName: 'Ana',
          );
      await run();
      await run();
      expect(gateway.sent, hasLength(1));
    });

    test('a corrected phone gets the message; the same one does not', () async {
      final id = await appointment(DateTime(2027, 1, 15, 9));
      gateway.sendErrors['5352222222'] = WhatsAppError.noWhatsapp;
      await run();
      final ana = (await ClientRepository()
          .byId((await appointments.byId(id))!.clientId))!;
      Future<void> phone(String value) => ClientRepository().update(
            Client(
              id: ana.id,
              name: ana.name,
              phone: value,
              createdAt: ana.createdAt,
            ),
          );
      await phone('54444444');
      await run();
      expect(gateway.sent.single.phone, '5354444444');
      await phone('+53 5444-4444');
      await run();
      await phone('5444');
      await phone('54444444');
      await run();
      expect(gateway.sent, hasLength(1));
    });

    test('another client does not inherit what was sent', () async {
      final controller =
          AppointmentsController(notificationService: SilentNotifications());
      final real = now = DateTime.now();
      final id = await appointment(real.add(const Duration(hours: 40)));
      await run();
      final other = await client('Bea', '53333333');
      await controller.update(
        (await appointments.byId(id))!.copyWith(clientId: other),
        clientName: 'Bea',
      );
      // Less than two days left, like an appointment just made.
      expect((await reminders.current())[id]!.status, ReminderStatus.skipped);
    });

    test('a busy database does not forget that it was sent', () async {
      final id = await appointment(DateTime(2027, 1, 15, 9));
      gateway.whileSending = () => db.execute(
            'CREATE TRIGGER busy BEFORE UPDATE ON whatsapp_reminders '
            "BEGIN SELECT RAISE(ABORT, 'locked'); END",
          );
      final sender = ReminderSender(
        gateway: gateway,
        warn: (error) async => warnings.add(error),
        wait: (_) => db.execute('DROP TRIGGER IF EXISTS busy'),
        now: () => now,
      );
      expect(await sender.run(), isFalse);
      expect((await reminders.current())[id]!.status, ReminderStatus.sent);
    });

    test('one that becomes due while sending goes out too', () async {
      await appointment(DateTime(2027, 1, 15, 9));
      await appointment(DateTime(2027, 1, 15, 9, 0, 5), phone: '53333333');
      expect(await run(), isFalse);
      expect(gateway.sent.map((m) => m.phone), ['5352222222', '5353333333']);
      expect(gateway.connections, 1);
      expect(gateway.alarms.last, isNull);
    });

    test('a failure of the phone is retried and blames nobody', () async {
      await appointment(DateTime(2027, 1, 15, 9));
      gateway.connectError = WhatsAppError.fromCode('disk I/O error');
      expect(await run(), isTrue);
      expect(warnings, isEmpty);
    });

    test('never linked: it does not even connect', () async {
      SharedPreferences.setMockInitialValues({});
      await appointment(DateTime(2027, 1, 15, 9));
      expect(await run(keepAlive: true), isFalse);
      expect(gateway.connections, 0);
      expect(gateway.alarms, [null]);
    });
  });

  group('appointments', () {
    test('made for less than two days ahead gets no late reminder', () async {
      final controller = AppointmentsController(
        notificationService: SilentNotifications(),
      );
      final real = DateTime.now();
      Future<int> add(DateTime at) async => controller.add(
        Appointment(
          clientId: await client('Ana', '52222222'),
          dateTime: at,
          createdAt: real,
        ),
        clientName: 'Ana',
      );
      final soon = await add(real.add(const Duration(hours: 20)));
      final later = await add(real.add(const Duration(days: 5)));
      expect(
        (await reminders.current()).map((id, r) => MapEntry(id, r.status)),
        {soon: ReminderStatus.skipped},
      );

      // Moved closer: its time passed too.
      await controller.update(
        (await appointments.byId(later))!
            .copyWith(dateTime: real.add(const Duration(hours: 30))),
        clientName: 'Ana',
      );
      expect((await reminders.current()).keys, {soon, later});
      now = DateTime.now();
      await run();
      expect(gateway.sent, isEmpty);

      await controller.delete(soon);
      expect(await db.query('whatsapp_reminders'), hasLength(1));
    });
  });

  group('controller', () {
    test('linking skips what was already late and sets the alarm', () async {
      SharedPreferences.setMockInitialValues({});
      gateway.account = null;
      final real = DateTime.now();
      final late = await appointment(real.add(const Duration(hours: 5)));
      final ahead = await appointment(DateTime(real.year + 1, 3, 10, 9));
      final controller = WhatsAppController(gateway);
      await controller.refresh();
      expect(controller.linked, isFalse);
      expect(controller.dropped, isFalse);
      expect(
        controller.stateOf((await appointments.byId(ahead))!),
        ReminderState.none,
      );

      final linking = controller.link('51111111');
      await pumpEventQueue();
      expect(controller.code, 'ABCD-1234');
      expect(gateway.requestedPhone, '5351111111');
      gateway.typed.complete();
      await linking;

      expect(controller.linked, isTrue);
      expect(controller.code, isNull);
      expect(gateway.alarms.last, DateTime(real.year + 1, 3, 8, 9));
      expect(gateway.sendNowCalls, 0);
      expect(
        controller.stateOf((await appointments.byId(late))!),
        ReminderState.skipped,
      );
      expect(
        controller.stateOf((await appointments.byId(ahead))!),
        ReminderState.scheduled,
      );

      gateway.account = null;
      await controller.refresh();
      expect(controller.dropped, isTrue);

      expect(await controller.unlink(), isTrue);
      expect(controller.dropped, isFalse);
      expect(gateway.alarms.last, isNull);
    });

    test('linking again sends what waited while it was dropped', () async {
      gateway.account = null;
      final id = await appointment(
        DateTime.now().add(const Duration(hours: 20)),
      );
      final controller = WhatsAppController(gateway);
      await controller.refresh();
      expect(controller.dropped, isTrue);
      expect(gateway.sendNowCalls, 0);

      gateway.typed.complete();
      await controller.link('51111111');
      expect(gateway.sendNowCalls, 1);
      expect(
        controller.stateOf((await appointments.byId(id))!),
        ReminderState.queued,
      );
    });

    test('cancelling is not an error; a refusal is explained', () async {
      SharedPreferences.setMockInitialValues({});
      gateway.account = null;
      final controller = WhatsAppController(gateway);
      final linking = controller.link('51111111');
      await pumpEventQueue();
      await controller.cancelLinking();
      await linking;
      expect(controller.error, isNull);
      expect(controller.busy, isFalse);

      gateway.linkError = WhatsAppError.offline;
      await controller.link('51111111');
      expect(controller.error, contains('internet'));
    });

    test('a failed attempt is shown without starting another one', () async {
      final id = await appointment(
        DateTime.now().add(const Duration(hours: 20)),
      );
      final controller = WhatsAppController(gateway);
      await controller.refresh();
      expect(gateway.sendNowCalls, 1);

      gateway.sendErrors['5352222222'] = WhatsAppError.rejected;
      now = DateTime.now();
      expect(await run(), isTrue);
      gateway.changed();
      await pumpEventQueue();
      expect(gateway.sendNowCalls, 1);

      gateway.sendErrors.clear();
      await run();
      gateway.changed();
      await pumpEventQueue();
      expect(
        controller.stateOf((await appointments.byId(id))!),
        ReminderState.sent,
      );
    });

    test('linked but never written down: nothing goes out late', () async {
      SharedPreferences.setMockInitialValues({});
      final id = await appointment(
        DateTime.now().add(const Duration(hours: 20)),
      );
      final controller = WhatsAppController(gateway);
      await controller.refresh();
      expect(controller.phone, '51111111');
      expect(gateway.sendNowCalls, 0);
      expect(
        controller.stateOf((await appointments.byId(id))!),
        ReminderState.skipped,
      );
    });

    test('what is waiting is sent when the app is opened', () async {
      final real = DateTime.now();
      final id = await appointment(real.add(const Duration(hours: 20)));
      final controller = WhatsAppController(gateway);
      await controller.refresh();
      expect(gateway.sendNowCalls, 1);
      expect(
        controller.stateOf((await appointments.byId(id))!),
        ReminderState.queued,
      );
    });
  });

  group('storage', () {
    test('version 6 gets the new table and keeps its data', () async {
      await db.execute('DROP TABLE whatsapp_reminders');
      final id = await appointment(DateTime(2027, 1, 15, 9));
      await AppDatabase.upgradeSchemaForTest(db, 6);
      expect((await appointments.byId(id))!.clientPhone, '52222222');
      await run();
      expect(gateway.sent, hasLength(1));
    });

    test('a backup remembers what was sent', () async {
      await appointment(DateTime(2027, 1, 15, 9));
      await run();
      final backup = await BackupService().buildBackup();
      await db.delete('whatsapp_reminders');
      await BackupService().restoreBackup(backup);
      await run();
      expect(gateway.sent, hasLength(1));
    });

    test('restoring does not send what was already late', () async {
      now = DateTime.now();
      final id = await appointment(now.add(const Duration(hours: 40)));
      final backup = await BackupService().buildBackup();
      await BackupService().restoreBackup(backup);
      expect((await reminders.current())[id]!.status, ReminderStatus.skipped);
      expect(await reminders.due(now), isEmpty);
    });

    test('an older backup does not inherit reminders of others', () async {
      now = DateTime(2031, 1, 13, 9);
      await appointment(DateTime(2031, 1, 15, 9));
      final backup = (await BackupService().buildBackup()).replaceFirst(
        ',"whatsapp_reminders":[]',
        '',
      );
      expect(backup, isNot(contains('whatsapp_reminders')));
      await run();
      expect(await db.query('whatsapp_reminders'), hasLength(1));
      await BackupService().restoreBackup(backup);
      expect(await db.query('whatsapp_reminders'), isEmpty);
    });
  });
}
