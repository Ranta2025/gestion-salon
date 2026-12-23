import '../../services/api_client.dart';
import '../models/models.dart';
import 'client_repository.dart';

/// Lectura de clientas contra la API del salón, con SQLite como caché (S2, S3).
///
/// El servidor manda cuando hay red: lo que devuelve se vuelca en la base local,
/// y lo que ve la pantalla es siempre esa base. Sin red se responde desde la
/// misma base y el llamador se entera por [lastReadWasCache] para poder marcar la
/// pantalla como desactualizada, en vez de mostrar datos viejos como si fueran
/// de ahora.
///
/// La pantalla lee la base y no la respuesta cruda a propósito: las escrituras
/// siguen siendo locales hasta que exista la cola con idempotencia (T4), así que
/// una clienta recién creada en el teléfono todavía no existe en el servidor.
/// Devolver solo lo que dijo el servidor la haría desaparecer de la lista aunque
/// siga guardada. Lo que sí queda pendiente: una clienta borrada en el servidor
/// no se borra de la caché todavía (hay turnos que apuntan a ella).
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
      await _local.upsertRemote(_parse(body));
      return await _local.search(query);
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
      // Sin id no hay con qué reconocerla: se insertaría de nuevo en cada lectura.
      final id = row['id'];
      if (id == null) continue;
      clients.add(
        Client(
          remoteId: '$id',
          name: name.trim(),
          phone: row['phone']?.toString(),
          notes: row['notes']?.toString(),
          createdAt: DateTime.tryParse('${row['created_at']}') ??
              DateTime.now(),
        ),
      );
    }
    return clients;
  }
}
