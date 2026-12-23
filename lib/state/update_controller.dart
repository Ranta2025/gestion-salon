import 'package:flutter/foundation.dart';

import '../services/updater.dart';

/// App-level update state shared by every visit to Ajustes.
///
/// The controller owns the installed version, the available update, the
/// current message, the check/download flags and the live download progress.
/// Leaving the settings screen never cancels or forgets an operation: the
/// panel only displays this state.
class UpdateController extends ChangeNotifier {
  UpdateController(this._updater);

  final Updater _updater;

  AppVersion? _installed;
  UpdateInfo? _available;
  String? _message;
  bool _checking = false;
  bool _downloading = false;
  double? _progress;
  Future<void>? _checkFuture;
  Future<void>? _installFuture;
  bool _disposed = false;

  AppVersion? get installed => _installed;
  UpdateInfo? get available => _available;
  String? get message => _message;
  bool get checking => _checking;
  bool get downloading => _downloading;
  double? get progress => _progress;

  Future<void> loadInstalled() async {
    if (_installed != null) return;
    try {
      _installed = await _updater.currentVersion();
      _notify();
    } catch (_) {
      _message = 'No se pudo leer la versión instalada.';
      _notify();
    }
  }

  /// Checks GitHub for a newer release; reuses a running check or download.
  Future<void> check() {
    final running = _checkFuture;
    if (running != null) return running;
    final installing = _installFuture;
    if (installing != null) return installing;
    late final Future<void> future;
    future = _runCheck().whenComplete(() {
      if (identical(_checkFuture, future)) _checkFuture = null;
    });
    _checkFuture = future;
    return future;
  }

  Future<void> _runCheck() async {
    _checking = true;
    _message = null;
    _notify();
    try {
      final latest = await _updater.fetchLatest();
      final installed = _installed ?? await _updater.currentVersion();
      _installed = installed;
      _available = latest.isNewerThan(installed) ? latest : null;
      _message = _available == null ? 'Ya tenés la última versión.' : null;
    } on UpdateException catch (e) {
      _message = e.message;
    } catch (_) {
      _message = 'Algo salió mal. Probá de nuevo.';
    } finally {
      _checking = false;
      _notify();
    }
  }

  /// Downloads and installs [available]; reuses a running check or download.
  Future<void> install() {
    final running = _installFuture;
    if (running != null) return running;
    final checking = _checkFuture;
    if (checking != null) return checking;
    if (_available == null) return Future<void>.value();
    late final Future<void> future;
    future = _runInstall().whenComplete(() {
      if (identical(_installFuture, future)) _installFuture = null;
    });
    _installFuture = future;
    return future;
  }

  Future<void> _runInstall() async {
    final available = _available;
    if (available == null) return;
    _downloading = true;
    _message = null;
    _progress = null;
    _notify();
    try {
      final started = await _updater.downloadAndInstall(
        available,
        onProgress: (value) {
          _progress = value;
          _notify();
        },
      );
      _message = started
          ? 'Abriendo el instalador…'
          : 'Permití "Instalar apps desconocidas" para Gestion Salon y tocá '
              'de nuevo Descargar e instalar.';
    } on UpdateException catch (e) {
      _message = e.message;
    } catch (_) {
      _message = 'Algo salió mal. Probá de nuevo.';
    } finally {
      _downloading = false;
      _progress = null;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
