import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Falló la API y el servidor ya dijo por qué.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// El salón no está: sin red, DNS caído o timeout. Se trata distinto de un error
/// de negocio porque es lo que habilita el modo offline (S3).
class ApiUnreachable extends ApiException {
  ApiUnreachable({String message = 'Sin conexión con el salón', this.cause})
      : super(message);

  /// La excepción original (DNS, TLS, timeout...). La pantalla no la muestra,
  /// pero sin ella "sin conexión" es imposible de diagnosticar.
  final Object? cause;
}

/// 401: el token venció o no es válido. La app tiene que volver al login.
class ApiUnauthorized extends ApiException {
  ApiUnauthorized([super.message = 'La sesión venció'])
      : super(statusCode: 401);
}

/// Cliente HTTP de la API del salón: un solo lugar para la base, el token y el
/// mapeo de errores. Todo lo que sea HTTP pasa por acá.
class ApiClient {
  ApiClient({
    required this.baseUrl,
    http.Client? client,
    Duration? timeout,
  })  : _client = client ?? http.Client(),
        _timeout = timeout ?? const Duration(seconds: 10);

  /// Base de la API SIN barra final. Se puede pisar en build:
  ///   flutter build apk --dart-define=API_BASE_URL=http://192.168.1.10:8080/api/v1
  /// (útil para probar contra el stack local sin tocar código).
  static const String defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://salon-saas-api-fawf.onrender.com/api/v1',
  );

  final String baseUrl;
  final http.Client _client;
  final Duration _timeout;

  /// Token de sesión. Lo pone SessionService; nadie más lo escribe.
  String? token;

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? query,
  }) =>
      _send('GET', path, query: query);

  Future<Map<String, dynamic>> post(String path, Object body) =>
      _send('POST', path, body: body);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    var uri = Uri.parse('$baseUrl$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query);
    }

    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json';
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      final streamed = await _client.send(request).timeout(_timeout);
      response = await http.Response.fromStream(streamed).timeout(_timeout);
    } on SocketException catch (e) {
      throw _unreachable(method, uri, e);
    } on TimeoutException catch (e) {
      throw _unreachable(method, uri, e,
          'El salón tardó demasiado en responder');
    } on http.ClientException catch (e) {
      throw _unreachable(method, uri, e);
    } on HandshakeException catch (e) {
      throw _unreachable(method, uri, e);
    }

    final map = _decode(response.body);

    if (response.statusCode == 401) {
      throw ApiUnauthorized();
    }
    if (response.statusCode >= 400) {
      final error = map['error'];
      final message =
          error is String ? error : 'Error ${response.statusCode}';
      throw ApiException(message, statusCode: response.statusCode);
    }
    return map;
  }

  ApiUnreachable _unreachable(String method, Uri uri, Object cause,
      [String? message]) {
    if (kDebugMode) {
      debugPrint('[api] $method $uri -> ${cause.runtimeType}: $cause');
    }
    return message == null
        ? ApiUnreachable(cause: cause)
        : ApiUnreachable(message: message, cause: cause);
  }

  /// Una respuesta que no es JSON no puede tumbar la pantalla: se devuelve vacío
  /// y el llamador decide. El servidor siempre contesta JSON, pero un proxy
  /// intermedio puede devolver HTML.
  Map<String, dynamic> _decode(String body) {
    if (body.isEmpty) return const {};
    try {
      final decoded = jsonDecode(body);
      if (decoded is List) return {'items': decoded};
      return decoded is Map<String, dynamic> ? decoded : const {};
    } on FormatException {
      return const {};
    }
  }

  void close() => _client.close();
}
