import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/state/update_controller.dart';
import 'package:gestion_salon/services/updater.dart';

const _installed = AppVersion(name: '0.1.0', code: 1);

final _current = UpdateInfo.parse(
  '{"versionName":"0.1.0","versionCode":1,"apkUrl":"https://github.com/Ranta2025/gestion-salon/releases/download/v0.1.0/gestion-salon.apk","sha256":"${'a' * 64}"}',
);

final _newer = UpdateInfo.parse(
  '{"versionName":"0.2.0","versionCode":2,"apkUrl":"https://github.com/Ranta2025/gestion-salon/releases/download/v0.2.0/gestion-salon.apk","sha256":"${'b' * 64}","notes":"Más categorías"}',
);

class _FakeUpdater implements Updater {
  _FakeUpdater({
    this.latest,
    this.fetchHold,
    this.installHold,
    this.fetchError,
    this.installError,
    this.installStarts = true,
  });

  UpdateInfo? latest;
  Completer<void>? fetchHold;
  Completer<void>? installHold;
  Object? fetchError;
  Object? installError;
  bool installStarts;
  int fetchCalls = 0;
  int installCalls = 0;
  final installed = <UpdateInfo>[];
  void Function(double)? onProgress;

  @override
  Future<AppVersion> currentVersion() async => _installed;

  @override
  Future<UpdateInfo> fetchLatest() async {
    fetchCalls++;
    await fetchHold?.future;
    if (fetchError != null) throw fetchError!;
    return latest ?? _current;
  }

  @override
  Future<bool> downloadAndInstall(
    UpdateInfo info, {
    void Function(double)? onProgress,
  }) async {
    installCalls++;
    this.onProgress = onProgress;
    installed.add(info);
    await installHold?.future;
    if (installError != null) throw installError!;
    return installStarts;
  }
}

void main() {
  group('UpdateController', () {
    test('loadInstalled exposes the installed version', () async {
      final controller = UpdateController(_FakeUpdater());
      expect(controller.installed, isNull);
      await controller.loadInstalled();
      expect(controller.installed?.name, '0.1.0');
      expect(controller.installed?.code, 1);
      controller.dispose();
    });

    test(
      'check() twice while pending fetches once and keeps the result',
      () async {
        final hold = Completer<void>();
        final updater = _FakeUpdater(latest: _newer, fetchHold: hold);
        final controller = UpdateController(updater);
        var notifications = 0;
        controller.addListener(() => notifications++);
        await controller.loadInstalled();
        final before = notifications;

        final first = controller.check();
        final second = controller.check();
        expect(identical(first, second), isTrue);
        expect(updater.fetchCalls, 1);
        expect(controller.checking, isTrue);
        expect(controller.message, isNull);
        expect(notifications, before + 1);

        hold.complete();
        await Future.wait([first, second]);
        expect(updater.fetchCalls, 1);
        expect(controller.checking, isFalse);
        expect(controller.available?.versionName, '0.2.0');
        expect(controller.message, isNull);
        controller.dispose();
      },
    );

    test('check() keeps the up-to-date message after completion', () async {
      final controller = UpdateController(_FakeUpdater(latest: _current));
      await controller.loadInstalled();
      await controller.check();
      expect(controller.available, isNull);
      expect(controller.message, 'Ya tenés la última versión.');
      expect(controller.checking, isFalse);
      controller.dispose();
    });

    test('check() keeps the error message after completion', () async {
      final controller = UpdateController(
        _FakeUpdater(
          fetchError: const UpdateException(
            'No se pudo buscar. Revisá tu conexión.',
          ),
        ),
      );
      await controller.loadInstalled();
      await controller.check();
      expect(controller.message, 'No se pudo buscar. Revisá tu conexión.');
      expect(controller.checking, isFalse);
      controller.dispose();
    });

    test(
      'an unexpected check failure keeps the generic error message',
      () async {
        final controller = UpdateController(
          _FakeUpdater(fetchError: StateError('boom')),
        );
        await controller.loadInstalled();
        await controller.check();
        expect(controller.message, 'Algo salió mal. Probá de nuevo.');
        expect(controller.checking, isFalse);
        controller.dispose();
      },
    );

    test(
      'install() twice while pending downloads once and reports progress',
      () async {
        final hold = Completer<void>();
        final updater = _FakeUpdater(latest: _newer, installHold: hold);
        final controller = UpdateController(updater);
        await controller.loadInstalled();
        await controller.check();
        expect(controller.available?.versionName, '0.2.0');
        var notifications = 0;
        controller.addListener(() => notifications++);
        final before = notifications;

        final first = controller.install();
        final second = controller.install();
        expect(identical(first, second), isTrue);
        expect(updater.installCalls, 1);
        expect(controller.downloading, isTrue);
        expect(notifications, before + 1);

        final progressBefore = notifications;
        updater.onProgress!(0.4);
        expect(controller.progress, 0.4);
        expect(notifications, progressBefore + 1);

        hold.complete();
        await Future.wait([first, second]);
        expect(updater.installCalls, 1);
        expect(controller.downloading, isFalse);
        expect(controller.progress, isNull);
        expect(controller.message, 'Abriendo el instalador…');
        expect(updater.installed.single.versionName, '0.2.0');
        controller.dispose();
      },
    );

    test('install() keeps the permission message when Android asks', () async {
      final updater = _FakeUpdater(latest: _newer, installStarts: false);
      final controller = UpdateController(updater);
      await controller.loadInstalled();
      await controller.check();
      await controller.install();
      expect(
        controller.message,
        'Permití "Instalar apps desconocidas" para Gestion Salon y tocá de nuevo Descargar e instalar.',
      );
      expect(controller.downloading, isFalse);
      controller.dispose();
    });

    test('install() keeps the download error message', () async {
      final updater = _FakeUpdater(
        latest: _newer,
        installError: const UpdateException(
          'Se cortó la descarga. Tocá de nuevo y sigue desde donde quedó.',
        ),
      );
      final controller = UpdateController(updater);
      await controller.loadInstalled();
      await controller.check();
      await controller.install();
      expect(
        controller.message,
        'Se cortó la descarga. Tocá de nuevo y sigue desde donde quedó.',
      );
      expect(controller.downloading, isFalse);
      expect(controller.progress, isNull);
      controller.dispose();
    });

    test('check() while a download runs starts nothing new', () async {
      final hold = Completer<void>();
      final updater = _FakeUpdater(latest: _newer, installHold: hold);
      final controller = UpdateController(updater);
      await controller.loadInstalled();
      await controller.check();
      final download = controller.install();
      final check = controller.check();
      expect(identical(check, download), isTrue);
      expect(updater.fetchCalls, 1);
      expect(updater.installCalls, 1);
      hold.complete();
      await Future.wait([download, check]);
      controller.dispose();
    });
  });
}
