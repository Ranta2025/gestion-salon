import 'package:flutter/foundation.dart';

import '../../data/models/models.dart';
import '../../data/repositories/catalog_repository.dart';

class CatalogController extends ChangeNotifier {
  final CatalogRepository _repository;

  CatalogController({CatalogRepository? repository})
      : _repository = repository ?? CatalogRepository();

  List<ServiceItem> services = const [];
  List<ExpenseCategory> expenseCategories = const [];
  bool loading = true;

  /// Bumped after every edit: movements show the names stored here.
  final ValueNotifier<int> revision = ValueNotifier(0);

  Future<void> _changed() async {
    await refresh();
    revision.value++;
  }

  Future<void> refresh() async {
    loading = true;
    notifyListeners();
    services = await _repository.services(activeOnly: false);
    expenseCategories =
        await _repository.expenseCategories(activeOnly: false);
    loading = false;
    notifyListeners();
  }

  Future<void> saveService(ServiceItem item) async {
    await _repository.upsertService(item);
    await _changed();
  }

  Future<void> toggleService(ServiceItem item) async {
    await _repository.setServiceActive(item.id!, !item.active);
    await _changed();
  }

  Future<void> deleteService(int id) async {
    await _repository.deleteService(id);
    await _changed();
  }

  Future<void> saveExpenseCategory(ExpenseCategory category) async {
    await _repository.upsertExpenseCategory(category);
    await _changed();
  }

  Future<void> toggleExpenseCategory(ExpenseCategory category) async {
    await _repository.upsertExpenseCategory(
      ExpenseCategory(
        id: category.id,
        name: category.name,
        active: !category.active,
      ),
    );
    await _changed();
  }

  Future<void> deleteExpenseCategory(int id) async {
    await _repository.deleteExpenseCategory(id);
    await _changed();
  }

  @override
  void dispose() {
    revision.dispose();
    super.dispose();
  }
}
