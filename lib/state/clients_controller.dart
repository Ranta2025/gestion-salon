import 'package:flutter/foundation.dart';

import '../../data/models/models.dart';
import '../../data/repositories/api_client_repository.dart';
import '../../data/repositories/client_repository.dart';
import '../../services/api_client.dart';
import 'session_controller.dart';

/// Lista de clientas. Con sesión lee del salón (S2); sin sesión, de SQLite.
///
/// Las escrituras (save/update/delete) siguen siendo locales: la cola con
/// idempotencia es T4. Por eso la lectura devuelve la caché y no la respuesta
/// cruda del servidor (ver [ApiClientRepository]), y buscar o guardar no
/// esperan a la red: solo [refresh] habla con el salón.
class ClientsController extends ChangeNotifier {
  final ClientRepository _repository;
  final SessionController? _session;
  bool _wasSignedIn = false;

  ClientsController({ClientRepository? repository, SessionController? session})
      : _repository = repository ?? ClientRepository(),
        _session = session {
    _wasSignedIn = session?.isSignedIn ?? false;
    session?.addListener(_onSessionChanged);
  }

  String query = '';

  /// What the Clientes screen lists: [all] narrowed by [query].
  List<Client> clients = const [];

  /// Every client, whatever is typed in the search box — for the pickers in
  /// the forms and to resolve a client by id.
  List<Client> all = const [];

  bool loading = true;

  /// true while the salon is being asked. The local list is already visible.
  bool syncing = false;

  /// true cuando la lista salió de la caché porque el salón no respondió (S3).
  /// La pantalla lo usa para avisar que los datos pueden estar viejos.
  bool stale = false;

  /// Mensaje del servidor si la lectura falló por algo distinto de la red.
  String? error;

  /// Bumped when a client changes: movements and appointments show its name.
  final ValueNotifier<int> revision = ValueNotifier(0);

  int _request = 0;
  Future<void>? _syncInFlight;

  Client? byId(int? id) => all.where((c) => c.id == id).firstOrNull;

  /// Entrar o salir de la sesión cambia de dónde se lee: se vuelve a leer sola.
  void _onSessionChanged() {
    final signedIn = _session!.isSignedIn;
    if (signedIn == _wasSignedIn) return;
    _wasSignedIn = signedIn;
    refresh();
  }

  /// Shows what is stored right away and then asks the salon. The server can
  /// take seconds to answer; the list never waits for it.
  Future<void> refresh() async {
    loading = true;
    notifyListeners();
    await _loadLocal();
    // Overlapping refreshes share one request.
    await (_syncInFlight ??= _sync().whenComplete(() => _syncInFlight = null));
    await _loadLocal();
  }

  Future<void> _loadLocal() async {
    final request = ++_request;
    final text = query;
    try {
      final everyone = await _repository.search('');
      final matching =
          text.trim().isEmpty ? everyone : await _repository.search(text);
      // Something newer was typed meanwhile: its result is the one that counts.
      if (request != _request) return;
      all = everyone;
      clients = matching;
    } finally {
      if (request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _sync() async {
    final session = _session;
    error = null;
    if (session == null || !session.isSignedIn) {
      stale = false;
      return;
    }

    syncing = true;
    notifyListeners();
    try {
      await session.ensureSalon();
      final salonId = session.salonId;
      if (salonId == null) {
        // Con token pero sin saber el salón (arrancó sin red): lo único honesto
        // es mostrar la caché marcada como vieja.
        stale = true;
        return;
      }
      final remote = ApiClientRepository(
        api: session.api,
        salonId: salonId,
        local: _repository,
      );
      await remote.search('');
      stale = remote.lastReadWasCache;
    } on ApiUnauthorized {
      // El token venció: la sesión se cierra y el gate vuelve al login.
      session.expireSession();
      stale = false;
    } on ApiException catch (e) {
      error = e.message;
      stale = true;
    } finally {
      syncing = false;
    }
  }

  /// Only reads the phone: one request per typed letter made searching depend
  /// on the network.
  Future<void> search(String text) async {
    query = text;
    await _loadLocal();
  }

  Future<int> save(Client client) async {
    final id = await _repository.insert(client);
    await _changed();
    return id;
  }

  /// A client that came from the salon is marked [Client.pendingSync], so the
  /// next read from the server does not undo the edit.
  Future<void> update(Client client) async {
    await _repository.update(
      Client(
        id: client.id,
        remoteId: client.remoteId,
        pendingSync: client.remoteId != null,
        name: client.name,
        phone: client.phone,
        notes: client.notes,
        createdAt: client.createdAt,
      ),
    );
    await _changed();
  }

  Future<void> delete(int id) async {
    await _repository.delete(id);
    await _changed();
  }

  Future<void> _changed() async {
    await _loadLocal();
    revision.value++;
  }

  @override
  void dispose() {
    _session?.removeListener(_onSessionChanged);
    revision.dispose();
    super.dispose();
  }
}
