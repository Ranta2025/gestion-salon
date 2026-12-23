import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';

import '../data/db/app_database.dart';

/// Local-only backup: the whole database serialized to one JSON file.
/// Export shares the file through the OS; import reads a file the user
/// picks. No server, no account, no network.
class BackupService {
  static const String format = 'gestion-salon-backup';
  static const int backupVersion = 1;

  static const List<String> _tables = [
    'clients',
    'services',
    'expense_categories',
    'movements',
    'cash_closes',
    'goals',
    'appointments',
  ];

  /// Tables added after the first release of the format. A backup made before
  /// they existed is still valid, so a missing one is read as empty.
  static const Set<String> _optionalTables = {'appointments'};

  /// The whole database as a JSON document.
  Future<String> buildBackup() async {
    final db = await AppDatabase.database;
    return const JsonEncoder.withIndent('  ').convert({
      'format': format,
      'version': backupVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'tables': {
        for (final table in _tables) table: await db.query(table),
      },
    });
  }

  Future<String> exportBackup() async {
    final content = await buildBackup();
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('.', '')
        .substring(0, 15);
    final file = File('${dir.path}/gestion_salon_backup_$stamp.json');
    await file.writeAsString(content);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'Respaldo Gestión Salón',
      ),
    );
    return file.path;
  }

  /// Restores the file the user picks. Returns a human-readable summary, or
  /// `null` if no file was picked.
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

  /// Replaces every table with the content of [raw].
  /// Throws [FormatException] on invalid files; existing data is only
  /// touched after the whole payload validates.
  Future<String> restoreBackup(String raw) async {
    final decoded = jsonDecode(raw);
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
      final rows = tables[table] ??
          (_optionalTables.contains(table) ? const <Object?>[] : null);
      if (rows is! List) {
        throw FormatException('Tabla faltante o inválida: $table');
      }
      parsed[table] = rows
          .whereType<Map>()
          .map((r) => r.map((k, v) => MapEntry(k.toString(), v)))
          .toList();
    }

    final db = await AppDatabase.database;
    await db.transaction((txn) async {
      for (final table in _tables.reversed) {
        await txn.delete(table);
      }
      for (final table in _tables) {
        final batch = txn.batch();
        for (final row in parsed[table]!) {
          batch.insert(
            table,
            row,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await batch.commit(noResult: true);
      }
    });

    final counts = parsed.entries
        .map((e) => '${e.key}: ${e.value.length}')
        .join(', ');
    return 'Datos restaurados ($counts)';
  }
}
