import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/services/updater.dart';

const _apk =
    'https://github.com/Ranta2025/gestion-salon/releases/download/v0.2.0/gestion-salon.apk';

String _manifest(Map<String, Object?> overrides) => jsonEncode({
  'versionName': '0.2.0',
  'versionCode': 2,
  'apkUrl': _apk,
  'sha256': 'a' * 64,
  'notes': 'Nuevas categorías',
  ...overrides,
});

void main() {
  group('UpdateInfo.parse', () {
    test('reads a valid manifest', () {
      final info = UpdateInfo.parse(_manifest({}));
      expect(info.versionName, '0.2.0');
      expect(info.versionCode, 2);
      expect(info.apkUrl, Uri.parse(_apk));
      expect(info.sha256, 'a' * 64);
      expect(info.notes, 'Nuevas categorías');
    });

    test('is newer only when its version code is higher', () {
      final info = UpdateInfo.parse(_manifest({}));
      expect(
        info.isNewerThan(const AppVersion(name: '0.1.0', code: 1)),
        isTrue,
      );
      expect(
        info.isNewerThan(const AppVersion(name: '0.2.0', code: 2)),
        isFalse,
      );
      expect(
        info.isNewerThan(const AppVersion(name: '0.3.0', code: 3)),
        isFalse,
      );
    });

    test(
      'rejects malformed manifests and APKs outside the project releases',
      () {
        for (final bad in [
          'no es json',
          '[]',
          _manifest({'versionCode': '2'}),
          _manifest({'versionName': null}),
          _manifest({'sha256': 'abc'}),
          _manifest({
            'apkUrl': 'http://github.com/Ranta2025/gestion-salon/releases/download/v0.2.0/x.apk',
          }),
          _manifest({
            'apkUrl': 'https://evil.example/Ranta2025/gestion-salon/releases/download/x.apk',
          }),
          _manifest({
            'apkUrl': 'https://github.com/otro/repo/releases/download/v1/x.apk',
          }),
        ]) {
          expect(
            () => UpdateInfo.parse(bad),
            throwsFormatException,
            reason: bad,
          );
        }
      },
    );
  });

  group('downloadVerified', () {
    late HttpServer server;
    late Directory dir;
    final body = utf8.encode('apk bytes ' * 1000);

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) {
        request.response
          ..contentLength = body.length
          ..add(body);
        request.response.close();
      });
      dir = await Directory.systemTemp.createTemp('salon_update_test');
    });

    tearDown(() async {
      await server.close(force: true);
      await dir.delete(recursive: true);
    });

    Uri url() => Uri.parse('http://127.0.0.1:${server.port}/app.apk');

    Future<HttpServer> serve(
      Future<void> Function(HttpRequest request) handler,
    ) async {
      await server.close(force: true);
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen(handler);
      return server;
    }

    Future<void> sendTruncated(
      HttpRequest request,
      List<int> full,
      int start,
      int chunk,
    ) async {
      final socket = await request.response.detachSocket(writeHeaders: false);
      if (start == 0) {
        socket.write(
          'HTTP/1.1 200 OK\r\nContent-Length: ${full.length}\r\nConnection: close\r\n\r\n',
        );
      } else {
        socket.write(
          'HTTP/1.1 206 Partial Content\r\nContent-Range: bytes $start-${full.length - 1}/${full.length}\r\nContent-Length: ${full.length - start}\r\nConnection: close\r\n\r\n',
        );
      }
      final end = (start + chunk).clamp(start, full.length);
      socket.add(full.sublist(start, end));
      await socket.flush();
      socket.destroy();
    }

    int rangeStart(String? header) =>
        int.parse(RegExp(r'bytes=(\d+)-').firstMatch(header!)!.group(1)!);

    test(
      'keeps the file and reports progress when the SHA-256 matches',
      () async {
        final target = File('${dir.path}/app.apk');
        final progress = <double>[];
        await downloadVerified(
          HttpClient(),
          url(),
          target,
          sha256.convert(body).toString(),
          onProgress: progress.add,
        );
        expect(await target.readAsBytes(), body);
        expect(File('${target.path}.part').existsSync(), isFalse);
        expect(progress.last, 1.0);
      },
    );

    test(
      'deletes the file and fails when the SHA-256 does not match',
      () async {
        final target = File('${dir.path}/app.apk');
        await expectLater(
          downloadVerified(HttpClient(), url(), target, 'b' * 64),
          throwsA(isA<UpdateException>()),
        );
        expect(target.existsSync(), isFalse);
        expect(File('${target.path}.part').existsSync(), isFalse);
      },
    );

    test('resumes with a Range request after a dropped connection', () async {
      final mid = body.length ~/ 2;
      final ranges = <String?>[];
      await serve((request) async {
        final range = request.headers.value(HttpHeaders.rangeHeader);
        ranges.add(range);
        if (range == null) {
          await sendTruncated(request, body, 0, mid);
          return;
        }
        final rest = body.sublist(mid);
        request.response
          ..statusCode = HttpStatus.partialContent
          ..headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $mid-${body.length - 1}/${body.length}',
          )
          ..contentLength = rest.length
          ..add(rest);
        await request.response.close();
      });

      final target = File('${dir.path}/app.apk');
      final progress = <double>[];
      await downloadVerified(
        HttpClient(),
        url(),
        target,
        sha256.convert(body).toString(),
        onProgress: progress.add,
      );
      expect(ranges, [null, 'bytes=$mid-']);
      expect(await target.readAsBytes(), body);
      expect(File('${target.path}.part').existsSync(), isFalse);
      expect(progress.last, 1.0);
    });

    test(
      'keeps partial bytes after repeated drops and continues later',
      () async {
        var drop = true;
        var drops = 0;
        await serve((request) async {
          final range = request.headers.value(HttpHeaders.rangeHeader);
          final start = range == null ? 0 : rangeStart(range);
          if (drop) {
            drops++;
            await sendTruncated(request, body, start, 200);
            return;
          }
          if (range == null) {
            request.response
              ..contentLength = body.length
              ..add(body);
          } else {
            final rest = body.sublist(start);
            request.response
              ..statusCode = HttpStatus.partialContent
              ..headers.set(
                HttpHeaders.contentRangeHeader,
                'bytes $start-${body.length - 1}/${body.length}',
              )
              ..contentLength = rest.length
              ..add(rest);
          }
          await request.response.close();
        });

        final target = File('${dir.path}/app.apk');
        final part = File('${target.path}.part');
        await expectLater(
          downloadVerified(
            HttpClient(),
            url(),
            target,
            sha256.convert(body).toString(),
          ),
          throwsA(isA<UpdateException>()),
        );
        expect(target.existsSync(), isFalse);
        expect(part.existsSync(), isTrue);
        final kept = await part.length();
        expect(kept, greaterThan(0));
        expect(drops, greaterThan(1));

        drop = false;
        await downloadVerified(
          HttpClient(),
          url(),
          target,
          sha256.convert(body).toString(),
        );
        expect(await target.readAsBytes(), body);
        expect(part.existsSync(), isFalse);
      },
    );

    test('restarts from zero when the server ignores Range', () async {
      final target = File('${dir.path}/app.apk');
      final part = File('${target.path}.part');
      await part.writeAsBytes(body.sublist(0, 100));
      String? rangeSeen;
      await serve((request) async {
        rangeSeen = request.headers.value(HttpHeaders.rangeHeader);
        request.response
          ..contentLength = body.length
          ..add(body);
        await request.response.close();
      });
      await downloadVerified(
        HttpClient(),
        url(),
        target,
        sha256.convert(body).toString(),
      );
      expect(rangeSeen, 'bytes=100-');
      expect(await target.readAsBytes(), body);
      expect(part.existsSync(), isFalse);
    });

    test('reuses an already verified APK without downloading', () async {
      final target = File('${dir.path}/app.apk');
      await target.writeAsBytes(body);
      var requests = 0;
      await serve((request) async {
        requests++;
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      });
      final progress = <double>[];
      await downloadVerified(
        HttpClient(),
        url(),
        target,
        sha256.convert(body).toString(),
        onProgress: progress.add,
      );
      expect(requests, 0);
      expect(await target.readAsBytes(), body);
      expect(progress, [1.0]);
    });

    test(
      'reports unknown length as -1 when the server sends no Content-Length',
      () async {
        await serve((request) async {
          request.response.write('part');
          await request.response.flush();
          await request.response.close();
        });
        final target = File('${dir.path}/app.apk');
        final progress = <double>[];
        await downloadVerified(
          HttpClient(),
          url(),
          target,
          sha256.convert(utf8.encode('part')).toString(),
          onProgress: progress.add,
        );
        expect(progress, contains(-1));
        expect(progress.last, 1.0);
      },
    );
  });

  group('PlatformUpdater.fetchLatest', () {
    late HttpServer server;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    Future<HttpServer> serve(
      Future<void> Function(HttpRequest request) handler,
    ) async {
      await server.close(force: true);
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen(handler);
      return server;
    }

    PlatformUpdater updaterFor(
      HttpServer target, {
      void Function(Duration delay)? onPause,
    }) {
      return PlatformUpdater(
        client: HttpClient(),
        manifestUrl: Uri.parse('http://127.0.0.1:${target.port}/update.json'),
        retryPause: (delay) async {
          onPause?.call(delay);
        },
      );
    }

    Future<void> sendManifest(HttpRequest request, String body) async {
      request.response
        ..statusCode = HttpStatus.ok
        ..write(body);
      await request.response.close();
    }

    Matcher throwsUpdateMessage(String message) {
      return throwsA(
        isA<UpdateException>().having((e) => e.message, 'message', message),
      );
    }

    test('retries a 503 and then returns the manifest', () async {
      var requests = 0;
      final pauses = <Duration>[];
      final s = await serve((request) async {
        requests++;
        if (requests == 1) {
          request.response.statusCode = HttpStatus.serviceUnavailable;
          await request.response.close();
          return;
        }
        await sendManifest(request, _manifest({}));
      });

      final info = await updaterFor(s, onPause: pauses.add).fetchLatest();

      expect(info.versionName, '0.2.0');
      expect(info.versionCode, 2);
      expect(requests, 2);
      expect(pauses, [const Duration(seconds: 2)]);
    });

    test('retries when the connection drops mid-response', () async {
      final body = utf8.encode(_manifest({}));
      var requests = 0;
      final s = await serve((request) async {
        requests++;
        if (requests == 1) {
          final socket = await request.response.detachSocket(
            writeHeaders: false,
          );
          socket.write(
            'HTTP/1.1 200 OK\r\nContent-Length: ${body.length}\r\nConnection: close\r\n\r\n',
          );
          socket.add(body.sublist(0, body.length ~/ 2));
          await socket.flush();
          socket.destroy();
          return;
        }
        request.response
          ..statusCode = HttpStatus.ok
          ..add(body);
        await request.response.close();
      });

      final info = await updaterFor(s).fetchLatest();

      expect(info.versionCode, 2);
      expect(requests, 2);
    });

    test('gives up after 3 attempts when the server keeps failing', () async {
      var requests = 0;
      final s = await serve((request) async {
        requests++;
        request.response.statusCode = HttpStatus.serviceUnavailable;
        await request.response.close();
      });

      await expectLater(
        updaterFor(s).fetchLatest(),
        throwsUpdateMessage('No se pudo buscar. Probá de nuevo.'),
      );
      expect(requests, 3);
    });

    test('does not retry a 404 when no version is published', () async {
      var requests = 0;
      final s = await serve((request) async {
        requests++;
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      });

      await expectLater(
        updaterFor(s).fetchLatest(),
        throwsUpdateMessage('Todavía no hay versiones publicadas.'),
      );
      expect(requests, 1);
    });

    test('does not retry an invalid manifest', () async {
      var requests = 0;
      final s = await serve((request) async {
        requests++;
        await sendManifest(request, 'no es json');
      });

      await expectLater(
        updaterFor(s).fetchLatest(),
        throwsUpdateMessage('La información de la versión nueva no es válida.'),
      );
      expect(requests, 1);
    });

    test('retries a refused connection three times then reports it', () async {
      final probe = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final port = probe.port;
      await probe.close(force: true);
      final pauses = <Duration>[];
      final updater = PlatformUpdater(
        client: HttpClient(),
        manifestUrl: Uri.parse('http://127.0.0.1:$port/update.json'),
        retryPause: (delay) async {
          pauses.add(delay);
        },
      );

      await expectLater(
        updater.fetchLatest(),
        throwsUpdateMessage('No se pudo buscar. Revisá tu conexión.'),
      );
      expect(pauses, [const Duration(seconds: 2), const Duration(seconds: 4)]);
    });
  });

  group('PlatformUpdater.downloadAndInstall', () {
    test('removes older downloaded APKs and nothing else', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      HttpOverrides.global = null;
      final cache = await Directory.systemTemp.createTemp('salon_cache');
      addTearDown(() => cache.delete(recursive: true));
      final updates = Directory('${cache.path}/updates')..createSync();
      final body = utf8.encode('new apk');
      File('${updates.path}/gestion-salon-1.apk').writeAsStringSync('old');
      File('${updates.path}/gestion-salon-2.apk').writeAsStringSync('old');
      File('${updates.path}/gestion-salon-2.apk.part').writeAsStringSync('x');
      File('${updates.path}/gestion-salon-3.apk').writeAsBytesSync(body);
      File('${updates.path}/otra.apk').writeAsStringSync('keep');
      File('${updates.path}/gestion-salon-3.apk.part').writeAsStringSync('x');
      File('${cache.path}/gestion-salon-1.apk').writeAsStringSync('keep');

      const channel = MethodChannel('gestion_salon/updater');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'cacheDir' ? cache.path : 'started',
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final started = await PlatformUpdater().downloadAndInstall(
        UpdateInfo(
          versionName: '0.4.0',
          versionCode: 3,
          apkUrl: Uri.parse(_apk),
          sha256: sha256.convert(body).toString(),
          notes: '',
        ),
      );

      expect(started, isTrue);
      expect(
        updates.listSync().map((f) => f.uri.pathSegments.last).toList()..sort(),
        ['gestion-salon-3.apk', 'otra.apk'],
      );
      expect(File('${cache.path}/gestion-salon-1.apk').existsSync(), isTrue);
    });
  });
}
