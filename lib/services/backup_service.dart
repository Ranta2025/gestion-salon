import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';

import '../data/db/app_database.dart';
import '../data/models/models.dart';
import '../data/repositories/reminder_repository.dart';

/// Local-only backup: the whole database serialized to one JSON file.
/// Export shares the file through the OS; import reads a file the user
/// picks. No server, no account, no network.
class BackupService {
  static const String format = 'gestion-salon-backup';
  static const int backupVersion = 1;

  /// Primary result codes of SQLite.
  static const int _sqliteError = 1;
  static const int _sqliteConstraint = 19;

  /// Parents first: rows are inserted in this order and deleted in reverse.
  static const List<String> _tables = [
    'clients',
    'services',
    'expense_categories',
    'movements',
    'cash_closes',
    'goals',
    'appointments',
    'whatsapp_reminders',
  ];

  /// Added after the first release: files exported before don't have them and
  /// are still valid.
  static const Set<String> _optionalTables = {
    'appointments',
    'whatsapp_reminders',
  };

  /// How the app reads each table: a row these can't read would be stored
  /// and then break every screen that lists it.
  static final Map<String, Object Function(Map<String, Object?>)> _readers = {
    'clients': Client.fromMap,
    'services': ServiceItem.fromMap,
    'expense_categories': ExpenseCategory.fromMap,
    'movements': Movement.fromMap,
    'cash_closes': CashClose.fromMap,
    'goals': MonthlyGoal.fromMap,
    'appointments': Appointment.fromMap,
    'whatsapp_reminders': WhatsAppReminder.fromMap,
  };

  static const Map<String, String> _labels = {
    'clients': 'clientes',
    'movements': 'movimientos',
    'appointments': 'citas',
    'cash_closes': 'cierres',
  };

  /// The whole database as the JSON text of a backup file.
  Future<String> buildBackup() async {
    final db = await AppDatabase.database;
    // One transaction, so nothing changes between one table and the next.
    final tables = await db.transaction(
      (txn) async => {
        for (final table in _tables) table: await txn.query(table),
      },
    );
    return jsonEncode({
      'format': format,
      'version': backupVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'tables': tables,
    });
  }

  /// Returns false when the user closed the share sheet without sending it.
  Future<bool> exportBackup() async {
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('.', '')
        .substring(0, 15);
    final file = File('${dir.path}/gestion_salon_backup_$stamp.json');
    await file.writeAsString(await buildBackup());

    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'Respaldo Gestión Salón',
      ),
    );
    return result.status != ShareResultStatus.dismissed;
  }

  /// Lets the user pick a file and restores it. Returns a human-readable
  /// summary, or null if no file was chosen.
  Future<String?> importBackup() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Elegí tu archivo de respaldo',
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    final path = picked?.path;
    if (path == null) return null;
    return restoreBackup(await File(path).readAsString());
  }

  /// Replaces the data on this phone with the content of a backup file.
  /// Throws [FormatException] on invalid files; existing data is only
  /// touched after the whole payload validates.
  Future<String> restoreBackup(String raw) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const FormatException('El archivo no es un respaldo válido');
    }
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('El archivo no es un respaldo válido');
    }
    if (decoded['format'] != format) {
      throw const FormatException('El archivo no pertenece a Gestión Salón');
    }
    if (decoded['version'] != backupVersion) {
      throw FormatException(
        'Versión de respaldo no soportada: ${decoded['version']}',
      );
    }
    final tables = decoded['tables'];
    if (tables is! Map<String, Object?>) {
      throw const FormatException('El respaldo no contiene datos');
    }

    // Validate every table before mutating anything.
    final parsed = <String, List<Map<String, Object?>>>{};
    for (final table in _tables) {
      final rows = tables[table];
      if (rows == null && _optionalTables.contains(table)) continue;
      if (rows is! List || rows.any((row) => row is! Map<String, Object?>)) {
        throw FormatException('Tabla faltante o inválida: $table');
      }
      parsed[table] = rows.cast<Map<String, Object?>>();
      try {
        parsed[table]!.forEach(_readers[table]!);
      } catch (_) {
        throw FormatException('Hay datos dañados en la tabla $table');
      }
    }

    // They belong to the appointments of this phone: never left for others.
    if (parsed.containsKey('appointments')) {
      parsed.putIfAbsent('whatsapp_reminders', () => []);
    } else {
      parsed.remove('whatsapp_reminders');
    }

    try {
      await _replaceData(parsed);
    } on DatabaseException catch (e) {
      // Rolled back. Only a row that breaks the schema (repeated id, unknown
      // column…) is the file's fault; a full disk, for example, is not.
      final code = (e.getResultCode() ?? 0) & 0xff;
      if (code != _sqliteError && code != _sqliteConstraint) rethrow;
      throw const FormatException('El respaldo tiene datos dañados');
    }

    final counts = [
      for (final MapEntry(key: table, value: label) in _labels.entries)
        if (parsed.containsKey(table)) '${parsed[table]!.length} $label',
    ].join(', ');
    return 'Datos restaurados: $counts';
  }

  Future<void> _replaceData(
    Map<String, List<Map<String, Object?>>> parsed,
  ) async {
    final db = await AppDatabase.database;
    await db.transaction((txn) async {
      final keepsAppointments = !parsed.containsKey('appointments');
      final previousClients = keepsAppointments
          ? await txn.rawQuery(
              'SELECT * FROM clients WHERE id IN '
              '(SELECT client_id FROM appointments)',
            )
          : const <Map<String, Object?>>[];

      for (final table in _tables.reversed) {
        if (parsed.containsKey(table)) await txn.delete(table);
      }
      final batch = txn.batch();
      for (final MapEntry(key: table, value: rows) in parsed.entries) {
        for (final row in rows) {
          batch.insert(table, row);
        }
      }
      await batch.commit(noResult: true);

      if (keepsAppointments) await _relinkAppointments(txn, previousClients);
    });
    // Right away, before anything else can send the ones already late.
    await ReminderRepository().skipOverdue(DateTime.now());
  }

  /// A file without appointments leaves the current ones in place, but the
  /// client ids they point to now belong to the restored clients. Points each
  /// one back to its own client, adding the client if the file lacks it.
  Future<void> _relinkAppointments(
    Transaction txn,
    List<Map<String, Object?>> previousClients,
  ) async {
    final restored = await txn.query('clients');
    final newIds = <int, int>{};
    for (final client in previousClients) {
      newIds[client['id'] as int] = _findClient(client, restored) ??
          await txn.insert('clients', {...client}..remove('id'));
    }

    // Row by row from a snapshot: an id may be both an old and a new one.
    final rows = await txn.query('appointments', columns: ['id', 'client_id']);
    for (final row in rows) {
      final newId = newIds[row['client_id']];
      if (newId == null || newId == row['client_id']) continue;
      await txn.update(
        'appointments',
        {'client_id': newId},
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  /// The id [client] has in [restored], or null if the file lacks it. The name
  /// and the phone may have been edited since the backup, so they don't decide
  /// on their own.
  int? _findClient(
    Map<String, Object?> client,
    List<Map<String, Object?>> restored,
  ) {
    int? idWhere(bool Function(Map<String, Object?> row) test) =>
        restored.where(test).firstOrNull?['id'] as int?;

    // Two different salon ids are two people, whatever else they share.
    final remoteId = client['remote_id'];
    bool mayBeSame(Map<String, Object?> row) =>
        remoteId == null ||
        row['remote_id'] == null ||
        row['remote_id'] == remoteId;

    bool sameRecord(Map<String, Object?> row) =>
        row['id'] == client['id'] &&
        row['created_at'] == client['created_at'] &&
        mayBeSame(row);
    bool sameName(Map<String, Object?> row) => row['name'] == client['name'];

    return (remoteId == null
            ? null
            : idWhere((row) => row['remote_id'] == remoteId)) ??
        idWhere((row) => sameRecord(row) && sameName(row)) ??
        idWhere(
          (row) =>
              sameName(row) &&
              // Without a phone, only the moment they were added can tell two
              // namesakes apart.
              (row['created_at'] == client['created_at'] ||
                  client['phone'] != null && row['phone'] == client['phone']) &&
              mayBeSame(row),
        ) ??
        // Renamed after the backup.
        idWhere(sameRecord);
  }
}
