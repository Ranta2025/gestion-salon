import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_helpers.dart';
import '../../core/utils/reminder_rules.dart';
import '../db/app_database.dart';
import '../models/models.dart';

/// WhatsApp reminders. What has to be sent is worked out from the
/// appointments, so editing or cancelling one needs no bookkeeping here.
class ReminderRepository {
  /// Scheduled appointments whose reminder is not settled for their date.
  static const String _unsettled = '''
    FROM appointments a
    LEFT JOIN clients c ON a.client_id = c.id
    LEFT JOIN whatsapp_reminders r
      ON r.appointment_id = a.id AND r.date_time = a.date_time
    WHERE a.status = 'scheduled'
      AND (r.status IS NULL OR r.status = 'sending')
      AND a.date_time > ?
  ''';

  static const String _appointment =
      'SELECT a.*, c.name AS client_name, c.phone AS client_phone';

  /// Appointments still ahead whose message should already be out, the
  /// nearest first. Once an appointment starts its reminder is pointless.
  Future<List<Appointment>> due(DateTime now) async {
    final db = await AppDatabase.database;
    final rows = await db.rawQuery(
      '$_appointment $_unsettled AND a.date_time <= ? '
      'ORDER BY a.date_time, a.id',
      [
        DateHelpers.dateTimeKey(now),
        DateHelpers.dateTimeKey(reminderHorizon(now)),
      ],
    );
    return rows.map(Appointment.fromMap).toList();
  }

  /// Writes down that the message [messageId] of [appointment] is about to be
  /// sent. Returns false, and writes nothing, if the appointment is no longer
  /// as it was read: it may have been moved, cancelled, deleted or given to
  /// another client, or the phone corrected, while others were being sent.
  ///
  /// This and [settle] run in the worker, on a connection of its own. Each is a
  /// single statement so the app never has to wait for them.
  Future<bool> claim(
    Appointment appointment, {
    required String messageId,
    required int attempts,
    required DateTime now,
  }) async {
    final db = await AppDatabase.database;
    final written = await db.rawUpdate(
      '''
      INSERT OR REPLACE INTO whatsapp_reminders(
        appointment_id, date_time, status, message_id, attempts, updated_at)
      SELECT a.id, a.date_time, 'sending', ?, ?, ?
      FROM appointments a JOIN clients c ON a.client_id = c.id
      WHERE a.id = ? AND a.status = 'scheduled'
        AND a.date_time = ? AND a.date_time > ?
        AND a.client_id = ? AND c.phone IS ?
      ''',
      [
        messageId,
        attempts,
        DateHelpers.dateTimeKey(now),
        appointment.id,
        DateHelpers.dateTimeKey(appointment.dateTime),
        DateHelpers.dateTimeKey(now),
        appointment.clientId,
        appointment.clientPhone,
      ],
    );
    return written > 0;
  }

  /// Writes down how the message [messageId] ended. It does nothing if its
  /// record is gone because the appointment changed while it was being sent.
  Future<void> settle(
    String messageId,
    ReminderStatus status, {
    required int attempts,
    String? error,
    required DateTime now,
  }) async {
    final db = await AppDatabase.database;
    await db.update(
      'whatsapp_reminders',
      {
        'status': status.name,
        'attempts': attempts,
        'error': error,
        'updated_at': DateHelpers.dateTimeKey(now),
      },
      where: 'message_id = ?',
      whereArgs: [messageId],
    );
  }

  /// When the next message that is not due yet has to go out.
  Future<DateTime?> nextTime(DateTime now) async {
    final db = await AppDatabase.database;
    final rows = await db.rawQuery(
      'SELECT MIN(a.date_time) AS next $_unsettled',
      [DateHelpers.dateTimeKey(reminderHorizon(now))],
    );
    final next = rows.first['next'] as String?;
    if (next == null) return null;
    final time = reminderTimeFor(DateTime.parse(next));
    // An alarm in the past fires at once and would set itself again forever,
    // so a date stored in an unexpected format must not get one.
    return time.isAfter(now) ? time : now.add(const Duration(minutes: 15));
  }

  /// The records of the scheduled appointments, by appointment id.
  Future<Map<int, WhatsAppReminder>> current() async {
    final db = await AppDatabase.database;
    final rows = await db.rawQuery(
      'SELECT r.* FROM whatsapp_reminders r '
      'JOIN appointments a ON a.id = r.appointment_id '
      "AND a.date_time = r.date_time WHERE a.status = 'scheduled'",
    );
    return {
      for (final row in rows)
        row['appointment_id'] as int: WhatsAppReminder.fromMap(row),
    };
  }

  Future<void> save(WhatsAppReminder reminder) async {
    final db = await AppDatabase.database;
    await db.insert(
      'whatsapp_reminders',
      reminder.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Gives up on the messages that should already be out and were never tried:
  /// the appointment was just made ([id]) or, for all of them, WhatsApp was
  /// just linked or a backup restored. Writing late would surprise the client.
  Future<void> skipOverdue(DateTime now, {int? id}) async {
    final tried = await current();
    for (final appointment in await due(now)) {
      if (id != null && appointment.id != id) continue;
      if (tried.containsKey(appointment.id)) continue;
      await save(
        WhatsAppReminder(
          appointmentId: appointment.id!,
          dateTime: appointment.dateTime,
          status: ReminderStatus.skipped,
          updatedAt: now,
        ),
      );
    }
  }
}
