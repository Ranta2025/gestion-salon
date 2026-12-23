import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// SQLite access point. Single database, versioned schema, seeded catalogs.
///
/// Everything lives on-device: no network, no sync, no external storage
/// required for normal operation.
class AppDatabase {
  AppDatabase._();

  static const String _dbName = 'gestion_salon.db';
  static const int _dbVersion = 7;

  /// The open is memoized as a future, not as its result: every controller
  /// loads at launch, so several callers ask for the database before the
  /// first open finishes and all of them must share that one open.
  static Future<Database>? _opening;

  /// The background sender runs in its own isolate, next to the app. A
  /// connection shared by both would mix their transactions.
  static bool _ownConnection = false;

  static void useOwnConnection() => _ownConnection = true;

  static Future<void> close() async {
    final opening = _opening;
    _opening = null;
    await (await opening)?.close();
  }

  static Future<Database> get database async {
    final opening = _opening ??= _open();
    try {
      return await opening;
    } catch (_) {
      // A failed open must not be cached: the next caller retries.
      if (identical(_opening, opening)) _opening = null;
      rethrow;
    }
  }

  /// Visible for testing: lets unit tests inject an in-memory database.
  static void debugSetDatabase(Database db) =>
      _opening = Future.value(db);

  /// Visible for testing: exposes the schema creator so tests can build
  /// an in-memory database with the real structure and seed data.
  static Future<void> createSchemaForTest(Database db) =>
      _onCreate(db, _dbVersion);

  /// Visible for testing: builds the schema of a version-1 database (i.e.
  /// before the `appointments` table existed), so migration tests can
  /// simulate an existing install and then exercise the real upgrade path.
  /// Reuses [_onCreate] instead of duplicating the whole schema, then drops
  /// what version 1 didn't have yet.
  static Future<void> createV1SchemaForTest(Database db) async {
    await _onCreate(db, 1);
    await db.execute('DROP TABLE whatsapp_reminders');
    await db.execute('DROP INDEX IF EXISTS idx_appointments_date_time');
    await db.execute('DROP TABLE IF EXISTS appointments');
  }

  /// Visible for testing: exposes the real upgrade callback so tests can
  /// verify the migration path itself instead of duplicating its logic.
  static Future<void> upgradeSchemaForTest(Database db, int oldVersion) =>
      _onUpgrade(db, oldVersion, _dbVersion);

  /// Visible for testing: builds the schema of a version-2 database (i.e.
  /// after the `appointments` table existed but before its `status` column
  /// did), so migration tests can simulate an existing install and then
  /// exercise the real v2->v3 upgrade path. `_onCreate` always includes
  /// `status` now, so this can't just delegate to it for `appointments`
  /// like [createSchemaForTest] does — instead it recreates the table by
  /// hand, mirroring its pre-status shape (same trick [createV1SchemaForTest]
  /// uses: build everything else via `_onCreate`, then drop and rebuild just
  /// the one table that needs an earlier shape).
  static Future<void> createV2SchemaForTest(Database db) async {
    await _onCreate(db, 2);
    await db.execute('DROP TABLE whatsapp_reminders');
    await db.execute('DROP INDEX IF EXISTS idx_appointments_date_time');
    await db.execute('DROP TABLE IF EXISTS appointments');
    await db.execute('''
      CREATE TABLE appointments(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        client_id INTEGER NOT NULL REFERENCES clients(id),
        date_time TEXT NOT NULL,
        description TEXT,
        notification_id INTEGER,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_appointments_date_time ON appointments(date_time)',
    );
  }

  static Future<Database> _open() async {
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      singleInstance: !_ownConnection,
    );
  }

  /// Existing installs created before the `appointments` table (version 1)
  /// need it added explicitly — `onCreate` only runs for brand-new databases.
  static Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE appointments(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          client_id INTEGER NOT NULL REFERENCES clients(id),
          date_time TEXT NOT NULL,
          description TEXT,
          notification_id INTEGER,
          created_at TEXT NOT NULL
        )
      ''');
      await db.execute(
        'CREATE INDEX idx_appointments_date_time ON appointments(date_time)',
      );
    }
    if (oldVersion < 3) {
      // No `CHECK` constraint here, unlike `_onCreate`'s `status` column:
      // `ALTER TABLE ... ADD COLUMN` can't reliably carry a `CHECK`
      // constraint referencing the new column across the SQLite versions
      // sqflite bundles. Dart-level enum validation (`AppointmentStatusX
      // .fromDb`) is the safety net on this migration path instead — an
      // intentional, accepted asymmetry with the fresh-install schema.
      await db.execute(
        "ALTER TABLE appointments ADD COLUMN status TEXT NOT NULL "
        "DEFAULT 'scheduled'",
      );
    }
    // Versions 5 and 6 added remote_id and pending_sync for the salon account,
    // which the app no longer has. Both columns stay: backups made with
    // version 1.1.0 carry them, and so do the databases already upgraded.
    if (oldVersion < 5) {
      // Two builds used version 4 for different things: one added remote_id
      // and the other the indexes. Everything here checks what is already
      // there, so a database from either of them ends up complete.
      final columns = await db.rawQuery('PRAGMA table_info(clients)');
      if (!columns.any((c) => c['name'] == 'remote_id')) {
        await db.execute('ALTER TABLE clients ADD COLUMN remote_id TEXT');
      }
      await db.execute('DROP INDEX IF EXISTS idx_movements_date');
      await _createMovementIndexes(db);
    }
    if (oldVersion < 6) {
      // Its own version: a database already on 5 needs it too.
      final columns = await db.rawQuery('PRAGMA table_info(clients)');
      if (!columns.any((c) => c['name'] == 'pending_sync')) {
        await db.execute(
          'ALTER TABLE clients ADD COLUMN pending_sync '
          'INTEGER NOT NULL DEFAULT 0',
        );
      }
    }
    if (oldVersion < 7) await _createReminders(db);
  }

  /// State of the WhatsApp message of each appointment (version 7).
  static Future<void> _createReminders(Database db) => db.execute('''
      CREATE TABLE IF NOT EXISTS whatsapp_reminders(
        appointment_id INTEGER PRIMARY KEY,
        date_time TEXT NOT NULL,
        status TEXT NOT NULL
          CHECK(status IN ('sending','sent','failed','skipped')),
        message_id TEXT,
        attempts INTEGER NOT NULL DEFAULT 0,
        error TEXT,
        updated_at TEXT NOT NULL
      )
    ''');

  /// Indexes that let the aggregates of every refresh be answered from the
  /// index alone, without reading the whole `movements` table (version 5).
  static Future<void> _createMovementIndexes(Database db) async {
    // Totals by date range. Also covers what the plain `date` index did.
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_movements_date_totals '
      'ON movements(date, type, amount)',
    );
    // Monthly trend: must match the expression used in `monthlyTrend`.
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_movements_month_totals '
      'ON movements(substr(date, 1, 7), type, amount)',
    );
    // Employee names for the autocomplete and the filters.
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_movements_employee '
      'ON movements(employee)',
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE clients(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        remote_id TEXT,
        pending_sync INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE services(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        price REAL NOT NULL DEFAULT 0,
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE expense_categories(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE movements(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL CHECK(type IN ('income','expense')),
        amount REAL NOT NULL CHECK(amount > 0),
        date TEXT NOT NULL,
        service_id INTEGER REFERENCES services(id),
        expense_category_id INTEGER REFERENCES expense_categories(id),
        client_id INTEGER REFERENCES clients(id),
        employee TEXT,
        supplier TEXT,
        payment_method TEXT NOT NULL DEFAULT 'efectivo',
        note TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await _createMovementIndexes(db);
    await db.execute(
      'CREATE INDEX idx_movements_type ON movements(type)',
    );
    await db.execute(
      'CREATE INDEX idx_movements_client ON movements(client_id)',
    );

    await db.execute('''
      CREATE TABLE appointments(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        client_id INTEGER NOT NULL REFERENCES clients(id),
        date_time TEXT NOT NULL,
        description TEXT,
        notification_id INTEGER,
        created_at TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'scheduled'
          CHECK(status IN ('scheduled','cancelled','completed'))
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_appointments_date_time ON appointments(date_time)',
    );

    await _createReminders(db);

    await db.execute('''
      CREATE TABLE cash_closes(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL UNIQUE,
        total_income REAL NOT NULL,
        total_expense REAL NOT NULL,
        net REAL NOT NULL,
        closed_at TEXT NOT NULL,
        note TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE goals(
        month TEXT PRIMARY KEY,
        amount REAL NOT NULL
      )
    ''');

    await _seed(db);
  }

  /// Default catalogs so the app is useful from the first launch.
  static Future<void> _seed(Database db) async {
    const services = [
      'Corte',
      'Tinte',
      'Peinado',
      'Tratamiento',
      'Uñas',
      'Productos',
      'Otros',
    ];
    for (final name in services) {
      await db.insert('services', {'name': name, 'price': 0.0});
    }

    const categories = [
      'Productos',
      'Renta',
      'Luz',
      'Agua',
      'Internet',
      'Sueldos',
      'Mantenimiento',
      'Publicidad',
      'Otros',
    ];
    for (final name in categories) {
      await db.insert('expense_categories', {'name': name});
    }
  }
}
