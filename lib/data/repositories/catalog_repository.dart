import 'package:sqflite/sqflite.dart' show DatabaseException;

import '../db/app_database.dart';
import '../models/models.dart';

/// Another catalog entry (maybe a deactivated one) already has that name.
class DuplicateNameException implements Exception {}

/// Configurable catalogs: services (income categories with optional saved
/// price) and expense categories.
class CatalogRepository {
  /// Names are UNIQUE: turns that database error into one the UI can explain.
  Future<int> _upsert(String table, int? id, Map<String, Object?> map) async {
    final db = await AppDatabase.database;
    try {
      if (id == null) return await db.insert(table, map..remove('id'));
      await db.update(table, map, where: 'id = ?', whereArgs: [id]);
      return id;
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw DuplicateNameException();
      rethrow;
    }
  }

  /// Deletes the row, or only deactivates it when a movement uses it: deleting
  /// it would leave those movements without a category name.
  Future<void> _deleteOrDeactivate(String table, String column, int id) async {
    final db = await AppDatabase.database;
    await db.transaction((txn) async {
      final used = await txn.query(
        'movements',
        columns: ['id'],
        where: '$column = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (used.isEmpty) {
        await txn.delete(table, where: 'id = ?', whereArgs: [id]);
      } else {
        await txn.update(
          table,
          {'active': 0},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  Future<List<ServiceItem>> services({bool activeOnly = true}) async {
    final db = await AppDatabase.database;
    final rows = await db.query(
      'services',
      where: activeOnly ? 'active = 1' : null,
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(ServiceItem.fromMap).toList();
  }

  Future<int> upsertService(ServiceItem service) =>
      _upsert('services', service.id, service.toMap());

  Future<void> setServiceActive(int id, bool active) async {
    final db = await AppDatabase.database;
    await db.update(
      'services',
      {'active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteService(int id) =>
      _deleteOrDeactivate('services', 'service_id', id);

  Future<List<ExpenseCategory>> expenseCategories({
    bool activeOnly = true,
  }) async {
    final db = await AppDatabase.database;
    final rows = await db.query(
      'expense_categories',
      where: activeOnly ? 'active = 1' : null,
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(ExpenseCategory.fromMap).toList();
  }

  Future<int> upsertExpenseCategory(ExpenseCategory category) =>
      _upsert('expense_categories', category.id, category.toMap());

  Future<void> deleteExpenseCategory(int id) =>
      _deleteOrDeactivate('expense_categories', 'expense_category_id', id);
}
