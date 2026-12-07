import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../state/session_controller.dart';
import '../splash/splash_screen.dart';
import 'login_screen.dart';

/// Decide qué se ve al abrir la app: esperando, login o el negocio (S1).
///
/// Vive en la raíz para que ningún dato del salón se dibuje antes de tener
/// sesión. Los controllers de negocio siguen arrancando en `main()`, pero sus
/// pantallas están detrás de este gate.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();

    if (!session.ready) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!session.isSignedIn) {
      return const LoginScreen();
    }
    return const SplashScreen();
  }
}
