import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

/// Login contra la API del salón y persistencia del token (S1).
class SessionService {
  SessionService({ApiClient? api})
      : api = api ?? ApiClient(baseUrl: ApiClient.defaultBaseUrl);

  static const String _tokenKey = 'api_token';
  static const String _emailKey = 'api_email';

  final ApiClient api;

  bool get isSignedIn => api.token != null;

  /// Recupera el token guardado. No lo valida contra el servidor: si venció, la
  /// primera llamada devuelve ApiUnauthorized y el controller vuelve al login.
  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    api.token = prefs.getString(_tokenKey);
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
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_emailKey, email.trim());
  }

  Future<void> signOut() async {
    api.token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  /// El último correo usado, para no obligar a tipearlo de nuevo.
  Future<String?> lastEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_emailKey);
  }
}
