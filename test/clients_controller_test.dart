import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:gestion_salon/data/models/models.dart';
import 'package:gestion_salon/data/repositories/client_repository.dart';
import 'package:gestion_salon/services/api_client.dart';
import 'package:gestion_salon/services/session_service.dart';
import 'package:gestion_salon/state/clients_controller.dart';
import 'package:gestion_salon/state/session_controller.dart';

/// Base local en memoria: el controller se prueba contra el contrato del
/// repositorio, sin levantar SQLite.
class FakeLocalClients implements ClientRepository {
  final List<Client> rows = [];
  int _next = 1;

  @override
  Future<int> insert(Client client) async {
    final id = _next++;
    rows.add(Client(
      id: id,
      remoteId: client.remoteId,
      name: client.name,
      phone: client.phone,
      notes: client.notes,
      createdAt: client.createdAt,
    ));
    return id;
  }

  @override
  Future<void> update(Client client) async {
    final i = rows.indexWhere((c) => c.id == client.id);
    if (i >= 0) rows[i] = client;
  }

  @override
  Future<void> upsertRemote(List<Client> remote) async {
    for (final client in remote) {
      final i = rows.indexWhere((c) => c.remoteId == client.remoteId);
      if (i < 0) {
        await insert(client);
      } else {
        rows[i] = Client(
          id: rows[i].id,
          remoteId: client.remoteId,
          name: client.name,
          phone: client.phone,
          notes: client.notes,
          createdAt: client.createdAt,
        );
      }
    }
  }

  @override
  Future<List<Client>> search(String query) async {
    final q = query.trim().toLowerCase();
    return rows
        .where((c) => q.isEmpty || c.name.toLowerCase().contains(q))
        .toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _salon = 's-aurelia';

/// Responde como el servidor del salón. `clientsReply` decide qué pasa con la
/// lectura de clientas; login y /me siempre salen bien.
class FakeServer {
  FakeServer(this.clientsReply);

  final Future<http.Response> Function() clientsReply;
  int clientReads = 0;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    if (path.endsWith('/auth/login')) {
      return http.Response('{"token":"tok"}', 200);
    }
    if (path.endsWith('/me')) {
      return http.Response('{"salons":[{"id":"$_salon"}]}', 200);
    }
    if (path.endsWith('/salons/$_salon/clients')) {
      clientReads++;
      return clientsReply();
    }
    return http.Response('{"error":"no encontrado"}', 404);
  }
}

SessionController sessionFor(FakeServer server) {
  final api = ApiClient(
    baseUrl: 'https://salon.test/api/v1',
    client: MockClient(server.handle),
  );
  return SessionController(session: SessionService(api: api));
}

const _twoClients = '''
{"clients":[
  {"id":"r1","name":"Ana Ruiz","phone":"555","created_at":"2026-12-01T10:00:00Z"},
  {"id":"r2","name":"Bea Soto","phone":"556","created_at":"2026-12-02T10:00:00Z"}
]}''';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('con sesión lee las clientas del salón y las deja en la caché', () async {
    final server = FakeServer(() async => http.Response(_twoClients, 200));
    final session = sessionFor(server);
    await session.signIn('dueno@salon.local', 'x');
    final local = FakeLocalClients();
    final controller = ClientsController(repository: local, session: session);

    await controller.refresh();

    expect(controller.clients.map((c) => c.name), ['Ana Ruiz', 'Bea Soto']);
    expect(controller.stale, isFalse);
    expect(local.rows.map((c) => c.remoteId), ['r1', 'r2']);
  });

  test('leer dos veces no duplica las clientas en la caché', () async {
    final server = FakeServer(() async => http.Response(_twoClients, 200));
    final session = sessionFor(server);
    await session.signIn('dueno@salon.local', 'x');
    final local = FakeLocalClients();
    final controller = ClientsController(repository: local, session: session);

    await controller.refresh();
    await controller.refresh();

    expect(local.rows, hasLength(2));
  });

  test('sin red muestra la caché y la marca como desactualizada', () async {
    var online = true;
    final server = FakeServer(() async {
      if (online) return http.Response(_twoClients, 200);
      throw http.ClientException('sin red');
    });
    final session = sessionFor(server);
    await session.signIn('dueno@salon.local', 'x');
    final controller =
        ClientsController(repository: FakeLocalClients(), session: session);
    await controller.refresh(); // llena la caché con red

    online = false;
    await controller.refresh();

    expect(controller.clients.map((c) => c.name), ['Ana Ruiz', 'Bea Soto']);
    expect(controller.stale, isTrue);
  });

  test('una clienta creada en el teléfono no desaparece al leer del servidor',
      () async {
    final server = FakeServer(() async => http.Response(_twoClients, 200));
    final session = sessionFor(server);
    await session.signIn('dueno@salon.local', 'x');
    final controller =
        ClientsController(repository: FakeLocalClients(), session: session);

    // Hasta que exista la cola de escrituras (T4) esta ficha solo vive acá.
    await controller.save(Client(name: 'Solo Local', createdAt: DateTime(2026)));
    expect(server.clientReads, 0, reason: 'guardar no espera a la red');
    await controller.refresh();

    expect(controller.clients.map((c) => c.name), contains('Solo Local'));
    expect(controller.clients.map((c) => c.name), contains('Ana Ruiz'));
  });

  test('un 401 vence la sesión y se muestra lo local', () async {
    final server = FakeServer(() async => http.Response('{}', 401));
    final session = sessionFor(server);
    await session.signIn('dueno@salon.local', 'x');
    final local = FakeLocalClients();
    await local.insert(Client(name: 'Guardada', createdAt: DateTime(2026)));
    final controller = ClientsController(repository: local, session: session);

    await controller.refresh();

    expect(session.isSignedIn, isFalse);
    expect(controller.clients.map((c) => c.name), ['Guardada']);
  });

  test('sin sesión no llama al servidor', () async {
    final server = FakeServer(() async => http.Response(_twoClients, 200));
    final session = sessionFor(server); // sin signIn
    final local = FakeLocalClients();
    await local.insert(Client(name: 'Local', createdAt: DateTime(2026)));
    final controller = ClientsController(repository: local, session: session);

    await controller.refresh();

    expect(server.clientReads, 0);
    expect(controller.clients.map((c) => c.name), ['Local']);
  });

  test('al iniciar sesión se vuelve a leer sola desde el servidor', () async {
    final server = FakeServer(() async => http.Response(_twoClients, 200));
    final session = sessionFor(server);
    final controller =
        ClientsController(repository: FakeLocalClients(), session: session);
    await controller.refresh();
    expect(controller.clients, isEmpty);

    await session.signIn('dueno@salon.local', 'x');
    await Future<void>.delayed(Duration.zero);

    expect(server.clientReads, greaterThan(0));
  });
}
