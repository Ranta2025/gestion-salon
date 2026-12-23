import 'package:flutter/foundation.dart';

import '../core/utils/client_search.dart';
import '../data/models/models.dart';
import '../data/repositories/client_repository.dart';

/// The client list and its search box.
class ClientsController extends ChangeNotifier {
  final ClientRepository _repository;

  ClientsController({ClientRepository? repository})
      : _repository = repository ?? ClientRepository();

  String query = '';

  /// What the Clientes screen lists: [all] narrowed by [query].
  List<Client> clients = const [];

  /// Every client, whatever is typed in the search box — for the pickers in
  /// the forms and to resolve a client by id.
  List<Client> all = const [];

  bool loading = true;

  /// Bumped when a client changes: movements and appointments show its name.
  final ValueNotifier<int> revision = ValueNotifier(0);

  int _request = 0;

  Client? byId(int? id) => all.where((c) => c.id == id).firstOrNull;

  Future<void> refresh() async {
    final request = ++_request;
    try {
      final everyone = await _repository.search('');
      // A newer read is on its way: its result is the one that counts.
      if (request != _request) return;
      all = everyone;
      _filter();
    } finally {
      if (request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  void search(String text) {
    query = text;
    _filter();
    notifyListeners();
  }

  void _filter() =>
      clients = all.where((client) => matchesClient(client, query)).toList();

  Future<int> save(Client client) async {
    final id = await _repository.insert(client);
    await _changed();
    return id;
  }

  Future<void> update(Client client) async {
    await _repository.update(client);
    await _changed();
  }

  Future<void> delete(int id) async {
    await _repository.delete(id);
    await _changed();
  }

  Future<void> _changed() async {
    await refresh();
    revision.value++;
  }

  @override
  void dispose() {
    revision.dispose();
    super.dispose();
  }
}
