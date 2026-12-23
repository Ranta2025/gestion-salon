import '../../core/utils/client_search.dart';
import '../../core/utils/reminder_rules.dart';
import '../db/app_database.dart';
import '../models/models.dart';
import 'movement_repository.dart';

class ClientRepository {
  final MovementRepository _movements = MovementRepository();

  Future<int> insert(Client client) async {
    final db = await AppDatabase.database;
    final map = client.toMap()..remove('id');
    return db.insert('clients', map);
  }

  Future<void> update(Client client) async {
    final db = await AppDatabase.database;
    await db.transaction((txn) async {
      final before = await txn.query(
        'clients',
        columns: ['phone'],
        where: 'id = ?',
        whereArgs: [client.id],
      );
      final old = cubanDigits(before.firstOrNull?['phone'] as String?);
      final phone = cubanDigits(client.phone);
      if (old != null && phone != null && old != phone) {
        // The reminders went to the wrong number: they go out again. Not when
        // it is only missing for a while: it may come back unchanged.
        await txn.rawDelete(
          "DELETE FROM whatsapp_reminders WHERE status <> 'skipped' AND "
          'appointment_id IN (SELECT id FROM appointments '
          "WHERE client_id = ? AND status = 'scheduled')",
          [client.id],
        );
      }
      await txn.update(
        'clients',
        client.toMap(),
        where: 'id = ?',
        whereArgs: [client.id],
      );
    });
  }

  Future<void> delete(int id) async {
    final db = await AppDatabase.database;
    // Movements keep their client_id; joins degrade to null gracefully,
    // but we clear the link explicitly to avoid phantom references.
    // Both writes commit together, so a failure never leaves half of it.
    await db.transaction((txn) async {
      await txn.update(
        'movements',
        {'client_id': null},
        where: 'client_id = ?',
        whereArgs: [id],
      );
      await txn.delete('clients', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<Client?> byId(int id) async {
    final db = await AppDatabase.database;
    final rows =
        await db.query('clients', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Client.fromMap(rows.first);
  }

  /// Busca clientas por nombre O teléfono.
  ///
  /// Por teléfono es como se busca de verdad en un salón: llama la clienta y se la
  /// encuentra por su número. Antes de la lectura contra la API esto lo resolvía un
  /// filtro en Dart que miraba los dos campos; al pasar a leer la base quedó solo el
  /// nombre, y buscar un teléfono devolvía una lista vacía.
  ///
  /// Se filtra en Dart porque el LIKE de SQLite solo iguala mayúsculas sin acento:
  /// buscar "ángela" no encontraba a "Ángela".
  Future<List<Client>> search(String query) async {
    final db = await AppDatabase.database;
    final rows = await db.query('clients', orderBy: 'name COLLATE NOCASE');
    return rows
        .map(Client.fromMap)
        .where((client) => matchesClient(client, query))
        .toList();
  }

  /// Visit history: all income movements linked to this client.
  Future<List<Movement>> history(int clientId) =>
      _movements.query(
        filter: MovementFilter(
          type: MovementType.income,
          clientId: clientId,
        ),
      );

  Future<double> totalSpent(int clientId) async {
    final db = await AppDatabase.database;
    final rows = await db.rawQuery(
      "SELECT COALESCE(SUM(amount), 0) AS total FROM movements "
      "WHERE type = 'income' AND client_id = ?",
      [clientId],
    );
    return (rows.first['total'] as num).toDouble();
  }
}
