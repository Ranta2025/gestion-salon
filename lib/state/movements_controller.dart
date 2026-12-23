import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../data/models/models.dart';
import '../../data/repositories/movement_repository.dart';

class MovementsController extends ChangeNotifier {
  final MovementRepository _repository;

  MovementsController({MovementRepository? repository})
      : _repository = repository ?? MovementRepository();

  /// Rows per page; [summary] always covers every matching movement.
  static const int pageSize = 100;

  /// Bumped whenever stored movements may have changed (not when only the
  /// filter does), so Inicio and Reportes know they have to reload.
  final ValueNotifier<int> revision = ValueNotifier(0);

  MovementFilter filter = const MovementFilter();
  List<Movement> movements = const [];
  MovementSummary summary = MovementSummary.empty;
  List<String> employees = const [];
  bool loading = true;
  bool hasMore = false;

  int _request = 0;
  bool _loadingMore = false;

  /// Asks for as many rows as were already loaded, so editing a movement far
  /// down the list keeps it there.
  Future<void> refresh() {
    revision.value++;
    return _load(max(movements.length, pageSize));
  }

  Future<void> _load(int limit) async {
    final request = ++_request;
    loading = true;
    notifyListeners();
    try {
      final results = await Future.wait([
        _repository.query(filter: filter, limit: limit),
        _repository.summary(filter),
        _repository.distinctEmployees(),
      ]);
      // A newer load started meanwhile: its result is the one that counts.
      if (request != _request) return;
      movements = results[0] as List<Movement>;
      hasMore = movements.length == limit;
      summary = results[1] as MovementSummary;
      employees = results[2] as List<String>;
    } finally {
      if (request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> setFilter(MovementFilter next) async {
    filter = next;
    await _load(pageSize);
  }

  Future<void> loadMore() async {
    if (!hasMore || loading || _loadingMore) return;
    _loadingMore = true;
    final request = _request;
    try {
      final page = await _repository.query(
        filter: filter,
        limit: pageSize,
        offset: movements.length,
      );
      if (request != _request) return;
      movements = [...movements, ...page];
      hasMore = page.length == pageSize;
      notifyListeners();
    } finally {
      _loadingMore = false;
    }
  }

  Future<int> add(Movement movement) async {
    final id = await _repository.insert(movement);
    await refresh();
    return id;
  }

  Future<void> update(Movement movement) async {
    await _repository.update(movement);
    await refresh();
  }

  /// The row leaves the list before the database answers: the swiped tile is
  /// already gone from the screen and must not be rebuilt.
  Future<void> delete(int id) async {
    movements = movements.where((m) => m.id != id).toList();
    notifyListeners();
    try {
      await _repository.delete(id);
    } finally {
      await refresh();
    }
  }

  @override
  void dispose() {
    revision.dispose();
    super.dispose();
  }
}
