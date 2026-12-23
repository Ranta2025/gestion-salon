import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/formatters.dart';
import '../../services/backup_service.dart';

/// App-wide preferences + backup orchestration.
class SettingsController extends ChangeNotifier {
  static const String _currencyKey = 'currency_symbol';

  /// Left by version 1.1.0, which asked for a salon account.
  static const List<String> _accountKeys = [
    'api_token',
    'api_email',
    'api_salon_id',
  ];

  final BackupService _backup;

  SettingsController({BackupService? backup})
      : _backup = backup ?? BackupService();

  String currencySymbol = Formatters.currencySymbol;
  bool busy = false;
  String? lastMessage;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    currencySymbol = prefs.getString(_currencyKey) ?? '\$';
    Formatters.currencySymbol = currencySymbol;
    for (final key in _accountKeys) {
      await prefs.remove(key);
    }
    notifyListeners();
  }

  Future<void> setCurrency(String symbol) async {
    final trimmed = symbol.trim();
    if (trimmed.isEmpty) return;
    currencySymbol = trimmed;
    Formatters.currencySymbol = trimmed;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_currencyKey, trimmed);
    notifyListeners();
  }

  Future<void> exportBackup() => _run(
        () async {
          final shared = await _backup.exportBackup();
          return shared
              ? 'Respaldo generado. Guardalo en un lugar seguro.'
              : null;
        },
      );

  /// Restores a backup and, only if the data changed, runs [onRestored]
  /// before reporting success, so no screen keeps showing the previous data.
  Future<void> importBackup({
    required Future<void> Function() onRestored,
  }) =>
      _run(() async {
        final summary = await _backup.importBackup();
        if (summary == null) return null;
        await onRestored();
        return summary;
      });

  Future<void> _run(Future<String?> Function() action) async {
    busy = true;
    lastMessage = null;
    notifyListeners();
    try {
      lastMessage = await action();
    } on FormatException catch (e) {
      lastMessage = 'No se pudo restaurar: ${e.message}';
    } catch (e) {
      lastMessage = 'Ocurrió un error: $e';
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
