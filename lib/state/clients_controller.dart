import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/models/models.dart';
import '../../data/repositories/client_repository.dart';

class ClientsController extends ChangeNotifier {
  final ClientRepository _repository;

  ClientsController({ClientRepository? repository})
      : _repository = repository ?? ClientRepository();

  String query = '';
  List<Client> clients = const [];
  bool loading = true;

  static const Duration _searchDelay = Duration(milliseconds: 200);
  Timer? _searchTimer;
  int _request = 0;

  Future<void> refresh() async {
    final request = ++_request;
    loading = true;
    notifyListeners();
    final result = await _repository.search(query);
    // A newer search started meanwhile: an old, slower answer must not win.
    if (request != _request) return;
    clients = result;
    loading = false;
    notifyListeners();
  }

  /// Searches once the user pauses, instead of on every key press.
  void search(String value) {
    query = value.trim();
    _searchTimer?.cancel();
    _searchTimer = Timer(_searchDelay, refresh);
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    super.dispose();
  }

  Future<int> save(Client client) async {
    final id = await _repository.insert(client);
    await refresh();
    return id;
  }

  Future<void> update(Client client) async {
    await _repository.update(client);
    await refresh();
  }

  Future<void> delete(int id) async {
    await _repository.delete(id);
    await refresh();
  }
}
