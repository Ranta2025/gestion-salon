import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../state/session_controller.dart';
import '../home_shell.dart';
import '../splash/splash_screen.dart';
import 'login_screen.dart';

/// Decide qué se ve al abrir la app: esperando, login o el negocio (S1).
///
/// Vive en la raíz para que ningún dato del salón se dibuje antes de tener
/// sesión, y se queda ahí mientras la app está abierta: si la sesión se cierra
/// o vence, vuelve al login desde cualquier pantalla. Los controllers de negocio
/// siguen arrancando en `main()`, pero sus pantallas están detrás de este gate.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _wasSignedIn = false;
  bool _splashDone = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final signedIn = context.watch<SessionController>().isSignedIn;
    if (_wasSignedIn && !signedIn) {
      _splashDone = false;
      // Screens opened on top of the gate would keep showing salon data.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      });
    }
    _wasSignedIn = signedIn;
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();

    if (!session.ready) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!session.isSignedIn) return const LoginScreen();
    if (!_splashDone) {
      return SplashScreen(onDone: () => setState(() => _splashDone = true));
    }
    return const HomeShell();
  }
}
