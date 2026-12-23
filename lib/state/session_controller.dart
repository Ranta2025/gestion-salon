import 'package:flutter/foundation.dart';

import '../services/api_client.dart';
import '../services/session_service.dart';

/// Estado de sesión de la app: quién entró, si está entrando y por qué falló.
///
/// Es el primer controller que depende del servidor, así que marca la pauta de
/// los demás: `busy` mientras habla con la API, `error` con el mensaje que ya
/// mostró el salón, y ninguna excepción que llegue a la pantalla.
class SessionController extends ChangeNotifier {
  SessionController({SessionService? session})
      : _session = session ?? SessionService();

  final SessionService _session;

  bool ready = false;
  bool busy = false;
  String? error;
  String? email;

  bool get isSignedIn => _session.isSignedIn;

  /// Salón con el que se trabaja; null mientras no se resolvió.
  String? get salonId => _session.salonId;

  /// El cliente HTTP de la sesión, para que los repositorios remotos lo usen.
  ApiClient get api => _session.api;

  /// Completa el salón de una sesión que ya tenía token (ver SessionService).
  Future<void> ensureSalon() => _session.ensureSalon();

  /// Al arrancar: recupera token y el último correo. No llama al servidor.
  Future<void> restore() async {
    await _session.restore();
    email = await _session.lastEmail();
    ready = true;
    notifyListeners();
  }

  /// Devuelve true si quedó logueado. Nunca lanza: el error queda en `error`.
  Future<bool> signIn(String email, String password) async {
    busy = true;
    error = null;
    notifyListeners();

    try {
      await _session.signIn(email: email, password: password);
      this.email = email.trim();
      return true;
    } on ApiUnreachable {
      error = 'No pudimos llegar al salón. Revisá tu conexión.';
      return false;
    } on ApiUnauthorized {
      error = 'Correo o contraseña incorrectos.';
      return false;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    await _session.signOut();
    error = null;
    notifyListeners();
  }

  /// Lo llaman los demás controllers cuando una llamada devuelve 401.
  void expireSession() {
    if (!isSignedIn) return;
    _session.signOut();
    error = 'La sesión venció. Entrá de nuevo.';
    notifyListeners();
  }
}
