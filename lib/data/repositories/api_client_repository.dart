import '../../services/api_client.dart';
import '../models/models.dart';
import 'client_repository.dart';

/// Lectura de clientas contra la API del salón, con SQLite como caché (S2, S3).
///
/// El servidor manda cuando hay red: lo que devuelve se guarda en la base local
/// y es lo que se muestra. Sin red se responde desde la caché y el llamador se
/// entera por [lastReadWasCache] para poder marcar la pantalla como
/// desactualizada, en vez de mostrar datos viejos como si fueran de ahora.
///
/// Las escrituras siguen siendo locales en esta etapa: la cola con idempotencia
/// es T4. Acá solo se resuelve de dónde se lee.
class ApiClientRepository {
  ApiClientRepository({
    required this.api,
    required this.salonId,
    ClientRepository? local,
  }) : _local = local ?? ClientRepository();

  final ApiClient api;
  final String salonId;
  final ClientRepository _local;

  /// true cuando la última lectura salió de la caché porque el salón no
  /// respondió. La UI lo usa para avisar "sin conexión" (S3).
  bool lastReadWasCache = false;

  Future<List<Client>> search(String query) async {
    lastReadWasCache = false;
    try {
      final body = await api.get('/salons/$salonId/clients');
      final remote = _parse(body);
      await _cache(remote);
      return _filter(remote, query);
    } on ApiUnreachable {
      lastReadWasCache = true;
      return _local.search(query);
    }
  }

  /// Nombre del salón tal como lo devuelve el servidor, útil para el encabezado.
  /// Sin red devuelve null: no es un dato del que dependa la pantalla.
  Future<String?> salonName() async {
    try {
      final body = await api.get('/salons/$salonId');
      final salon = body['salon'];
      if (salon is Map && salon['name'] is String) {
        return salon['name'] as String;
      }
      return body['name'] as String?;
    } on ApiException {
      return null;
    }
  }

  /// El endpoint puede devolver `{"clients": [...]}` o una lista pelada según
  /// la versión del servidor: se aceptan las dos y lo desconocido se ignora en
  /// vez de tirar una excepción que tumbe la pantalla.
  List<Client> _parse(Map<String, dynamic> body) {
    final raw = body['clients'] ?? body['items'] ?? body['data'];
    final rows = raw is List ? raw : const [];
    final clients = <Client>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final name = row['name'];
      if (name is! String || name.trim().isEmpty) continue;
      clients.add(
        Client(
          remoteId: row['id'] as String?,
          name: name.trim(),
          phone: row['phone'] as String?,
          notes: row['notes'] as String?,
          createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
              DateTime.now(),
        ),
      );
    }
    return clients;
  }

  /// Deja la caché igual a lo que dijo el servidor: inserta lo nuevo y
  /// actualiza lo que ya estaba, matcheando por `remoteId`.
  Future<void> _cache(List<Client> remote) async {
    if (remote.isEmpty) return;
    final cached = await _local.search('');
    final byRemote = <String, Client>{
      for (final c in cached)
        if (c.remoteId != null) c.remoteId!: c,
    };

    for (final client in remote) {
      final existing = byRemote[client.remoteId];
      if (existing == null) {
        await _local.insert(client);
      } else {
        await _local.update(
          Client(
            id: existing.id,
            remoteId: client.remoteId,
            name: client.name,
            phone: client.phone,
            notes: client.notes,
            createdAt: client.createdAt,
          ),
        );
      }
    }
  }

  List<Client> _filter(List<Client> clients, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return clients;
    return clients
        .where((c) =>
            c.name.toLowerCase().contains(q) ||
            (c.phone ?? '').toLowerCase().contains(q))
        .toList();
  }
}
