import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

/// Where every release publishes its manifest.
final updateManifestUrl = Uri.parse(
  'https://github.com/Ranta2025/gestion-salon/releases/latest/download/update.json',
);

/// APKs are only accepted from this project's own GitHub releases.
const _allowedApkPrefix =
    'https://github.com/Ranta2025/gestion-salon/releases/download/';

class AppVersion {
  const AppVersion({required this.name, required this.code});

  final String name;
  final int code;
}

/// Contents of `update.json` attached to the latest release.
class UpdateInfo {
  const UpdateInfo({
    required this.versionName,
    required this.versionCode,
    required this.apkUrl,
    required this.sha256,
    required this.notes,
  });

  final String versionName;
  final int versionCode;
  final Uri apkUrl;
  final String sha256;
  final String notes;

  /// Parses and validates a manifest; throws [FormatException] otherwise.
  static UpdateInfo parse(String source) {
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException {
      throw const FormatException('update.json is not valid JSON');
    }
    if (json is! Map) {
      throw const FormatException('update.json must be an object');
    }
    final name = json['versionName'];
    final code = json['versionCode'];
    final url = json['apkUrl'];
    final hash = json['sha256'];
    final notes = json['notes'] ?? '';
    if (name is! String || name.isEmpty) {
      throw const FormatException('versionName');
    }
    if (code is! int || code < 1) throw const FormatException('versionCode');
    if (url is! String || !url.startsWith(_allowedApkPrefix)) {
      throw const FormatException('apkUrl');
    }
    if (hash is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
      throw const FormatException('sha256');
    }
    if (notes is! String) throw const FormatException('notes');
    return UpdateInfo(
      versionName: name,
      versionCode: code,
      apkUrl: Uri.parse(url),
      sha256: hash,
      notes: notes,
    );
  }

  bool isNewerThan(AppVersion installed) => versionCode > installed.code;
}

/// A failure the settings screen can explain to the person.
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _RetryableCheckFailure implements Exception {
  const _RetryableCheckFailure(this.error);

  final UpdateException error;
}

/// Downloads [url] into [target] and only keeps it when its SHA-256 matches
/// [expectedSha256].
///
/// A `.part` file keeps the bytes received so far: a dropped connection is
/// retried automatically with an HTTP `Range` request from the last byte, and
/// a later attempt after a failure resumes instead of starting from zero. A
/// server that ignores `Range` restarts cleanly, and an already verified
/// [target] (for example after granting the install permission) is reused
/// without downloading again. [onProgress] gets 0..1, or -1 when the total is
/// unknown.
Future<void> downloadVerified(
  HttpClient client,
  Uri url,
  File target,
  String expectedSha256, {
  void Function(double progress)? onProgress,
}) async {
  final partial = File('${target.path}.part');

  Future<void> discard(File file) async {
    try {
      if (file.existsSync()) await file.delete();
    } on FileSystemException {
      // Best effort: a leftover cache file is harmless.
    }
  }

  Future<void> discardBoth() async {
    await discard(target);
    await discard(partial);
  }

  if (target.existsSync()) {
    if (await _fileSha256Matches(target, expectedSha256)) {
      await discard(partial);
      onProgress?.call(1);
      return;
    }
    await discard(target);
  }

  var retriedFresh = false;
  for (var attempt = 0; attempt < _maxAttempts; attempt++) {
    var offset = partial.existsSync() ? await partial.length() : 0;
    var resumed = offset > 0;
    try {
      final request = await client.getUrl(url).timeout(_networkTimeout);
      if (offset > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
      }
      final response = await request.close().timeout(_networkTimeout);
      var total = -1;
      var append = false;

      if (response.statusCode == HttpStatus.partialContent) {
        final range = _parseContentRange(
          response.headers.value(HttpHeaders.contentRangeHeader),
        );
        final expectedLength = range == null ? -1 : range.end - range.start + 1;
        if (range == null ||
            range.start != offset ||
            (response.contentLength > 0 &&
                response.contentLength != expectedLength)) {
          await response.drain<void>();
          await discard(partial);
          throw const UpdateException(
            'La descarga llegó dañada. Probá de nuevo.',
          );
        }
        total = range.total ?? -1;
        append = true;
      } else if (response.statusCode == HttpStatus.ok) {
        // The server ignored Range: start over from byte zero.
        if (offset > 0) {
          await discard(partial);
          offset = 0;
          resumed = false;
        }
        total = response.contentLength;
      } else if (response.statusCode ==
          HttpStatus.requestedRangeNotSatisfiable) {
        await response.drain<void>();
        await discard(partial);
        if (resumed && !retriedFresh) {
          retriedFresh = true;
          continue;
        }
        throw const UpdateException(
          'La descarga llegó dañada. Probá de nuevo.',
        );
      } else {
        await response.drain<void>();
        throw UpdateException(
          'La descarga falló (${response.statusCode}). Probá de nuevo.',
        );
      }

      await target.parent.create(recursive: true);
      final sink = partial.openWrite(
        mode: append ? FileMode.append : FileMode.write,
      );
      var received = offset;
      try {
        await for (final chunk in response.timeout(_idleTimeout)) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(total > 0 ? received / total : -1);
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && received != total) {
        if (attempt + 1 < _maxAttempts) continue;
        throw const UpdateException(_interruptedMessage);
      }
      if (await _fileSha256Matches(partial, expectedSha256)) {
        if (target.existsSync()) await discard(target);
        await partial.rename(target.path);
        onProgress?.call(1);
        return;
      }
      await discard(partial);
      if (resumed && !retriedFresh) {
        retriedFresh = true;
        continue;
      }
      await discard(target);
      throw const UpdateException('La descarga llegó dañada. Probá de nuevo.');
    } on UpdateException {
      rethrow;
    } on SocketException {
      if (attempt + 1 < _maxAttempts) continue;
      throw const UpdateException(_interruptedMessage);
    } on TimeoutException {
      if (attempt + 1 < _maxAttempts) continue;
      throw const UpdateException(_interruptedMessage);
    } on HttpException {
      if (attempt + 1 < _maxAttempts) continue;
      throw const UpdateException(_interruptedMessage);
    } on HandshakeException {
      throw const UpdateException('No se pudo conectar de forma segura.');
    } on FileSystemException {
      await discardBoth();
      throw const UpdateException(
        'No se pudo guardar la descarga en el teléfono.',
      );
    }
  }
  throw const UpdateException(_interruptedMessage);
}

const _interruptedMessage =
    'Se cortó la descarga. Tocá de nuevo y sigue desde donde quedó.';
const _maxAttempts = 3;

class _ContentRange {
  const _ContentRange(this.start, this.end, this.total);

  final int start;
  final int end;
  final int? total;
}

_ContentRange? _parseContentRange(String? value) {
  if (value == null) return null;
  final match = RegExp(r'^bytes (\d+)-(\d+)/(\d+|\*)$')
      .firstMatch(value.trim());
  if (match == null) return null;
  final start = int.parse(match.group(1)!);
  final end = int.parse(match.group(2)!);
  if (end < start) return null;
  final total = match.group(3) == '*' ? null : int.parse(match.group(3)!);
  if (total != null && (total <= 0 || end >= total)) return null;
  return _ContentRange(start, end, total);
}

Future<bool> _fileSha256Matches(File file, String expectedSha256) async {
  try {
    final digest = _DigestSink();
    final hasher = sha256.startChunkedConversion(digest);
    await for (final chunk in file.openRead()) {
      hasher.add(chunk);
    }
    hasher.close();
    return digest.value.toString() == expectedSha256;
  } on FileSystemException {
    return false;
  }
}

const _networkTimeout = Duration(seconds: 15);
const _idleTimeout = Duration(seconds: 30);
const _checkTimeout = Duration(seconds: 30);
const _checkRetryDelays = [Duration(seconds: 2), Duration(seconds: 4)];

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// Removes earlier updates, finished or not, sitting next to [keep].
Future<void> _deleteOtherApks(File keep) async {
  final name = RegExp(r'^gestion-salon-.*\.apk(\.part)?$');
  final keepName = keep.uri.pathSegments.last;
  try {
    if (!await keep.parent.exists()) return;
    await for (final entry in keep.parent.list(followLinks: false)) {
      if (entry is! File) continue;
      final file = entry.uri.pathSegments.last;
      if (file == keepName || file == '$keepName.part') continue;
      if (!name.hasMatch(file)) continue;
      await entry.delete();
    }
  } on FileSystemException {
    // Best effort: a leftover cache file is harmless.
  }
}

/// Checks GitHub for a newer release and installs it.
abstract class Updater {
  Future<AppVersion> currentVersion();
  Future<UpdateInfo> fetchLatest();

  /// Returns false when Android first needs the "install unknown apps"
  /// permission; the person grants it and taps install again.
  Future<bool> downloadAndInstall(
    UpdateInfo info, {
    void Function(double)? onProgress,
  });
}

class PlatformUpdater implements Updater {
  PlatformUpdater({
    HttpClient? client,
    Uri? manifestUrl,
    Future<void> Function(Duration)? retryPause,
  }) : _client = client ?? (HttpClient()..connectionTimeout = _checkTimeout),
       _manifestUrl = manifestUrl ?? updateManifestUrl,
       _retryPause = retryPause ?? ((delay) => Future<void>.delayed(delay));

  static const _channel = MethodChannel('gestion_salon/updater');
  final HttpClient _client;
  final Uri _manifestUrl;
  final Future<void> Function(Duration) _retryPause;

  @override
  Future<AppVersion> currentVersion() async {
    final info = await _channel.invokeMapMethod<String, Object?>('appVersion');
    return AppVersion(
      name: info!['name']! as String,
      code: info['code']! as int,
    );
  }

  @override
  Future<UpdateInfo> fetchLatest() async {
    for (var attempt = 1; attempt <= _maxAttempts; attempt++) {
      try {
        return await _fetchLatestOnce();
      } on _RetryableCheckFailure catch (failure) {
        if (attempt >= _maxAttempts) throw failure.error;
        await _retryPause(_checkRetryDelays[attempt - 1]);
      }
    }
    throw StateError('fetchLatest attempts exhausted');
  }

  Future<UpdateInfo> _fetchLatestOnce() async {
    try {
      final request = await _client.getUrl(_manifestUrl).timeout(_checkTimeout);
      final response = await request.close().timeout(_checkTimeout);
      if (response.statusCode == HttpStatus.ok) {
        final body = await response
            .transform(utf8.decoder)
            .join()
            .timeout(_checkTimeout);
        return UpdateInfo.parse(body);
      }
      await response.drain<void>().timeout(_checkTimeout);
      if (response.statusCode == HttpStatus.tooManyRequests ||
          response.statusCode >= 500) {
        throw const _RetryableCheckFailure(
          UpdateException('No se pudo buscar. Probá de nuevo.'),
        );
      }
      throw const UpdateException('Todavía no hay versiones publicadas.');
    } on SocketException {
      throw const _RetryableCheckFailure(
        UpdateException('No se pudo buscar. Revisá tu conexión.'),
      );
    } on TimeoutException {
      throw const _RetryableCheckFailure(
        UpdateException('La búsqueda tardó demasiado. Probá de nuevo.'),
      );
    } on HttpException {
      throw const _RetryableCheckFailure(
        UpdateException('No se pudo buscar. Probá de nuevo.'),
      );
    } on HandshakeException {
      throw const UpdateException('No se pudo conectar de forma segura.');
    } on FormatException {
      throw const UpdateException(
        'La información de la versión nueva no es válida.',
      );
    }
  }

  @override
  Future<bool> downloadAndInstall(
    UpdateInfo info, {
    void Function(double)? onProgress,
  }) async {
    final cache = await _channel.invokeMethod<String>('cacheDir');
    if (cache == null) {
      throw const UpdateException(
        'No se pudo guardar la descarga en el teléfono.',
      );
    }
    final apk = File('$cache/updates/gestion-salon-${info.versionCode}.apk');
    await _deleteOtherApks(apk);
    await downloadVerified(
      _client,
      info.apkUrl,
      apk,
      info.sha256,
      onProgress: onProgress,
    );
    final started = await _channel.invokeMethod<String>('installApk', {
      'path': apk.path,
    });
    if (started == 'error') {
      throw const UpdateException('No se pudo abrir el instalador.');
    }
    return started == 'started';
  }
}
