import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_helpers.dart';
import '../db/app_database.dart';
import '../models/models.dart';

class AppointmentRepository {
  static const String _select = '''
    SELECT a.*, c.name AS client_name, c.phone AS client_phone
    FROM appointments a
    LEFT JOIN clients c ON a.client_id = c.id
  ''';

  Future<int> insert(Appointment appointment, {DatabaseExecutor? executor}) async {
    final db = executor ?? await AppDatabase.database;
    final map = appointment.toMap()..remove('id');
    return db.insert('appointments', map);
  }

  /// [executor] lets a caller run this update inside an existing
  /// transaction (e.g. `AppointmentsController.complete()` pairs this with
  /// a `Movement` insert so both writes commit or roll back together).
  Future<void> update(Appointment appointment, {DatabaseExecutor? executor}) async {
    if (executor == null) {
      // Together, so nothing is sent to the old client between the two.
      final db = await AppDatabase.database;
      return db.transaction((txn) => update(appointment, executor: txn));
    }
    // What was sent to another client says nothing about this one.
    await executor.rawDelete(
      'DELETE FROM whatsapp_reminders WHERE appointment_id = ? AND EXISTS '
      '(SELECT 1 FROM appointments WHERE id = ? AND client_id <> ?)',
      [appointment.id, appointment.id, appointment.clientId],
    );
    await executor.update(
      'appointments',
      appointment.toMap()..remove('created_at'),
      where: 'id = ?',
      whereArgs: [appointment.id],
    );
  }

  Future<void> delete(int id) async {
    final db = await AppDatabase.database;
    await db.transaction((txn) async {
      await txn.delete(
        'whatsapp_reminders',
        where: 'appointment_id = ?',
        whereArgs: [id],
      );
      await txn.delete('appointments', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<Appointment?> byId(int id, {DatabaseExecutor? executor}) async {
    final db = executor ?? await AppDatabase.database;
    final rows = await db.rawQuery('$_select WHERE a.id = ?', [id]);
    if (rows.isEmpty) return null;
    return Appointment.fromMap(rows.first);
  }

  /// Scheduled appointments at or after [from] (default: now), ordered
  /// chronologically ascending — feeds the appointments list/reminder
  /// enumeration. A cancelled or completed appointment is excluded even if
  /// its date is still in the future.
  Future<List<Appointment>> upcoming({DateTime? from}) async {
    final db = await AppDatabase.database;
    final reference = from ?? DateTime.now();
    final rows = await db.rawQuery(
      "$_select WHERE a.date_time >= ? AND a.status = 'scheduled' "
      'ORDER BY a.date_time ASC',
      [DateHelpers.dateTimeKey(reference)],
    );
    return rows.map(Appointment.fromMap).toList();
  }

  /// Every appointment regardless of status or date, newest first.
  Future<List<Appointment>> all() async {
    final db = await AppDatabase.database;
    final rows = await db.rawQuery('$_select ORDER BY a.date_time DESC');
    return rows.map(Appointment.fromMap).toList();
  }

  /// Appointments still to be attended, the oldest first. Overdue ones are
  /// included: they stay pending until they are charged or cancelled.
  Future<List<Appointment>> pending() async {
    final db = await AppDatabase.database;
    final rows = await db.rawQuery(
      "$_select WHERE a.status = 'scheduled' ORDER BY a.date_time, a.id",
    );
    return rows.map(Appointment.fromMap).toList();
  }

  /// One page of the completed or cancelled appointments, newest first.
  Future<List<Appointment>> finished({
    required int limit,
    int offset = 0,
  }) async {
    final db = await AppDatabase.database;
    final rows = await db.rawQuery(
      "$_select WHERE a.status != 'scheduled' "
      'ORDER BY a.date_time DESC, a.id DESC LIMIT ? OFFSET ?',
      [limit, offset],
    );
    return rows.map(Appointment.fromMap).toList();
  }
}
