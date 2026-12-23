import 'package:flutter/foundation.dart';

import '../../data/models/models.dart';
import '../../data/repositories/movement_repository.dart';

class MovementsController extends ChangeNotifier {
  final MovementRepository _repository;

  MovementsController({MovementRepository? repository})
      : _repository = repository ?? MovementRepository();

  static const int pageSize = 100;

  MovementFilter filter = const MovementFilter();

  /// Movements loaded so far for [filter]; [loadMore] appends the next page.
  List<Movement> movements = const [];

  /// Totals of every movement matching [filter], not only the loaded ones.
  Totals totals = Totals.zero;
  List<String> employees = const [];
  bool loading = true;
  bool hasMore = false;

  /// Grows when the stored movements may have changed, and not when the user
  /// only filters or scrolls. Screens with their own queries watch it.
  int revision = 0;

  int _request = 0;
  bool _loadingMore = false;

  /// Reloads what is on screen. It asks for as many rows as were already
  /// loaded, so editing a movement far down the list keeps it there.
  Future<void> refresh() {
    revision++;
    return _load(movements.length > pageSize ? movements.length : pageSize);
  }

  Future<void> setFilter(MovementFilter next) {
    filter = next;
    return _load(pageSize);
  }

  Future<void> _load(int limit) async {
    final request = ++_request;
    loading = true;
    notifyListeners();
    final (page, sums, names) = await (
      _repository.query(filter: filter, limit: limit),
      _repository.totals(filter),
      _repository.distinctEmployees(),
    ).wait;
    // A newer filter or refresh started meanwhile: its result wins.
    if (request != _request) return;
    movements = page;
    totals = sums;
    employees = names;
    hasMore = page.length == limit;
    loading = false;
    notifyListeners();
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

  Future<void> delete(int id) async {
    // Gone from the list right away: a dismissed row must leave the tree.
    movements = [
      for (final m in movements)
        if (m.id != id) m,
    ];
    notifyListeners();
    await _repository.delete(id);
    await refresh();
  }
}
