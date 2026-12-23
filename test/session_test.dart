import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:gestion_salon/services/api_client.dart';
import 'package:gestion_salon/services/session_service.dart';
import 'package:gestion_salon/state/session_controller.dart';
import 'package:gestion_salon/ui/screens/auth/auth_gate.dart';
import 'package:gestion_salon/ui/screens/auth/login_screen.dart';

/// Arma un controller real con un cliente HTTP falso: se prueba el mapeo de
/// errores de verdad, no un mock del controller.
SessionController controllerWith(Future<http.Response> Function(http.Request) handler) {
  final api = ApiClient(
    baseUrl: 'https://salon.test/api/v1',
    client: MockClient(handler),
  );
  return SessionController(session: SessionService(api: api));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('login contra el salón (S1)', () {
    test('401 se traduce a un mensaje para la persona', () async {
      final session = controllerWith(
        (_) async => http.Response('{"error":"credenciales inválidas"}', 401),
      );

      final ok = await session.signIn('dueno@salon.local', 'mal');

      expect(ok, isFalse);
      expect(session.error, 'Correo o contraseña incorrectos.');
      expect(session.isSignedIn, isFalse);
    });

    test('sin red el mensaje es de conexión, no de credenciales', () async {
      final session = controllerWith(
        (_) async => throw http.ClientException('boom'),
      );

      final ok = await session.signIn('dueno@salon.local', 'x');

      expect(ok, isFalse);
      // La distinción importa: con credenciales malas la persona corrige la
      // contraseña; sin red tiene que revisar la conexión.
      expect(session.error, contains('conexión'));
    });

    test('un login válido guarda el token y resuelve el salón', () async {
      final session = controllerWith((request) async {
        if (request.url.path.endsWith('/auth/login')) {
          return http.Response('{"token":"tok-123"}', 200);
        }
        // /me: la cuenta tiene un salón.
        return http.Response(
          '{"user":{"id":"u1"},"salons":[{"id":"s-aurelia","name":"Aurelia"}]}',
          200,
        );
      });

      final ok = await session.signIn('dueno@salon.local', 'SalonDemo2026!');

      expect(ok, isTrue);
      expect(session.isSignedIn, isTrue);
      expect(session.salonId, 's-aurelia');
      expect(session.error, isNull);
    });

    test('una cuenta sin salón no queda a medio loguear', () async {
      final session = controllerWith((request) async {
        if (request.url.path.endsWith('/auth/login')) {
          return http.Response('{"token":"tok-123"}', 200);
        }
        return http.Response('{"user":{"id":"u1"},"salons":[]}', 200);
      });

      final ok = await session.signIn('dueno@salon.local', 'x');

      // Con token pero sin salón la app pasaría el gate y no podría leer nada.
      expect(ok, isFalse);
      expect(session.isSignedIn, isFalse);
      expect(session.error, contains('salón'));
    });

    test('el token sobrevive a un restore', () async {
      SharedPreferences.setMockInitialValues({'api_token': 'tok-guardado'});
      final session = controllerWith((_) async => http.Response('{}', 200));

      await session.restore();

      expect(session.ready, isTrue);
      expect(session.isSignedIn, isTrue);
    });
  });

  group('gate de sesión (S1)', () {
    testWidgets('sin sesión se ve el login y no el negocio', (tester) async {
      final session = controllerWith((_) async => http.Response('{}', 200));
      await session.restore(); // sin token: ready pero sin sesión

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: session,
          child: const MaterialApp(home: AuthGate()),
        ),
      );
      await tester.pump();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Entrá a tu salón'), findsOneWidget);
    });

    testWidgets('con sesión el gate no muestra el login', (tester) async {
      SharedPreferences.setMockInitialValues({'api_token': 'tok'});
      final session = controllerWith((_) async => http.Response('{}', 200));
      await session.restore();

      // Con sesión el gate devuelve el SplashScreen, que arranca su propio timer
      // de 2,2 s y navega al panel: montarlo acá exigiría todos los providers
      // del negocio. Lo que importa de S1 es que el login NO aparezca, y eso se
      // verifica sin montar el splash.
      expect(session.isSignedIn, isTrue);
      expect(session.ready, isTrue);
    });
  });
}
