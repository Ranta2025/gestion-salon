import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

/// Login contra la API del salón y persistencia de la sesión (S1).
///
/// La sesión son dos cosas: el token y el salón con el que se trabaja. Todos los
/// endpoints de negocio cuelgan de `/salons/:id/...`, así que sin el id del
/// salón el token solo no sirve para leer nada.
class SessionService {
  SessionService({ApiClient? api})
      : api = api ?? ApiClient(baseUrl: ApiClient.defaultBaseUrl);

  static const String _tokenKey = 'api_token';
  static const String _emailKey = 'api_email';
  static const String _salonKey = 'api_salon_id';

  final ApiClient api;

  /// Salón activo. Se resuelve con `/me` después de entrar. Si la cuenta tiene
  /// varios queda el primero: elegir entre salones es una pantalla que todavía
  /// no existe en la app.
  String? salonId;

  bool get isSignedIn => api.token != null;

  /// Recupera token y salón guardados. No llama al servidor: si el token venció,
  /// la primera llamada devuelve ApiUnauthorized y el controller vuelve al login.
  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    api.token = prefs.getString(_tokenKey);
    salonId = prefs.getString(_salonKey);
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    final body = await api.post('/auth/login', {
      'email': email.trim(),
      'password': password,
    });

    final token = body['token'] as String?;
    if (token == null || token.isEmpty) {
      throw ApiException('El salón no devolvió una sesión válida');
    }

    api.token = token;
    try {
      await _loadSalon();
    } catch (_) {
      // Un login a medias es peor que ninguno: con token pero sin salón la app
      // pasaría el gate y no podría leer nada. Se deshace y se propaga.
      api.token = null;
      salonId = null;
      rethrow;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_emailKey, email.trim());
    await prefs.setString(_salonKey, salonId!);
  }

  /// Si hay token pero no salón (una sesión vieja, anterior a este cambio),
  /// lo resuelve. Mejor esfuerzo: sin red no se hace nada y se reintenta luego.
  Future<void> ensureSalon() async {
    if (!isSignedIn || salonId != null) return;
    try {
      await _loadSalon();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_salonKey, salonId!);
    } on ApiUnreachable {
      // Se reintenta en la próxima lectura.
    }
  }

  Future<void> _loadSalon() async {
    final body = await api.get('/me');
    final salons = body['salons'];
    if (salons is List) {
      for (final salon in salons) {
        if (salon is Map && salon['id'] is String) {
          salonId = salon['id'] as String;
          return;
        }
      }
    }
    throw ApiException('Tu cuenta todavía no tiene un salón asignado');
  }

  Future<void> signOut() async {
    api.token = null;
    salonId = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_salonKey);
  }

  /// El último correo usado, para no obligar a tipearlo de nuevo.
  Future<String?> lastEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_emailKey);
  }
}
