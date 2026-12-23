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
    await db.update(
      'clients',
      client.toMap(),
      where: 'id = ?',
      whereArgs: [client.id],
    );
  }

  /// Stores what the salon answered, matching by `remoteId`: inserts new
  /// clients and updates the ones that changed. Everything runs in one
  /// transaction, so two overlapping reads cannot insert the same client twice
  /// and a long list costs one disk write instead of one per client.
  ///
  /// Clients with [Client.pendingSync] keep the version edited on this phone.
  Future<void> upsertRemote(List<Client> remote) async {
    if (remote.isEmpty) return;
    final db = await AppDatabase.database;
    await db.transaction((txn) async {
      final rows = await txn.query('clients', where: 'remote_id IS NOT NULL');
      final known = {
        for (final client in rows.map(Client.fromMap)) client.remoteId: client,
      };
      final batch = txn.batch();
      final seen = <String>{};
      for (final client in remote) {
        final remoteId = client.remoteId;
        if (remoteId == null || !seen.add(remoteId)) continue;
        final existing = known[remoteId];
        if (existing == null) {
          batch.insert('clients', client.toMap()..remove('id'));
        } else if (!existing.pendingSync &&
            (existing.name != client.name ||
                existing.phone != client.phone ||
                existing.notes != client.notes)) {
          batch.update(
            'clients',
            {
              'name': client.name,
              'phone': client.phone,
              'notes': client.notes,
            },
            where: 'id = ?',
            whereArgs: [existing.id],
          );
        }
      }
      await batch.commit(noResult: true);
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
  /// `%` y `_` son comodines de SQL: si la persona los escribe, se escapan para que sean
  /// caracteres y no "traeme todo".
  Future<List<Client>> search(String query) async {
    final db = await AppDatabase.database;
    final q = query.trim();
    if (q.isEmpty) {
      final rows = await db.query('clients', orderBy: 'name COLLATE NOCASE');
      return rows.map(Client.fromMap).toList();
    }

    final esc = q.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');
    final pattern = '%$esc%';
    final rows = await db.query(
      'clients',
      where: r"name LIKE ? ESCAPE '\' OR phone LIKE ? ESCAPE '\'",
      whereArgs: [pattern, pattern],
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Client.fromMap).toList();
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
