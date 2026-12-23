import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme/app_palette.dart';
import '../core/utils/formatters.dart';
import '../services/backup_service.dart';
import '../services/brand_icon.dart';

/// App-wide preferences + backup orchestration.
class SettingsController extends ChangeNotifier {
  static const String _currencyKey = 'currency_symbol';
  static const String _paletteKey = 'palette';

  /// Left by version 1.1.0, which asked for a salon account.
  static const List<String> _accountKeys = [
    'api_token',
    'api_email',
    'api_salon_id',
  ];

  final BackupService _backup;
  final BrandIcon _brandIcon;

  SettingsController({BackupService? backup, BrandIcon? brandIcon})
      : _backup = backup ?? BackupService(),
        _brandIcon = brandIcon ?? const BrandIcon();

  String currencySymbol = Formatters.currencySymbol;
  AppPalette palette = AppPalette.petrol;
  bool busy = false;
  String? lastMessage;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    currencySymbol = prefs.getString(_currencyKey) ?? '\$';
    Formatters.currencySymbol = currencySymbol;
    palette = AppPalette.byId(prefs.getString(_paletteKey));
    // Again on every start: the last change may not have reached the launcher.
    unawaited(_brandIcon.apply(palette.id));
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

  /// Repaints the app and changes the launcher icon to match.
  Future<void> setPalette(AppPalette value) async {
    if (value == palette) return;
    palette = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_paletteKey, value.id);
    await _brandIcon.apply(value.id);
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
