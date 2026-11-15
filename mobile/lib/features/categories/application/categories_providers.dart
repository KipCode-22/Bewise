import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/flow_type.dart';
import '../../auth/application/auth_controller.dart';
import '../data/categories_api.dart';
import '../data/category.dart';

/// Catégories utilisables (communes + personnelles actives), par type. `null` = toutes.
/// Elles changent rarement : le résultat reste en mémoire tant que l'utilisateur est le même.
final categoriesProvider = FutureProvider.family<List<Category>, FlowType?>((ref, type) async {
  ref.watch(authControllerProvider.select((session) => session.value?.id));
  return ref.read(categoriesApiProvider).list(type: type);
});

/// Toutes les catégories d'un type, y compris les désactivées : sert à l'écran de gestion.
final manageCategoriesProvider = FutureProvider.family<List<Category>, FlowType>((ref, type) async {
  ref.watch(authControllerProvider.select((session) => session.value?.id));
  return ref.read(categoriesApiProvider).list(type: type, includeInactive: true);
});

/// Actions de gestion. Après chaque changement, les deux listes sont rechargées : le sélecteur
/// du formulaire d'opération reflète immédiatement une catégorie ajoutée ou désactivée.
class CategoryActions {
  CategoryActions(this._ref);

  final Ref _ref;

  Future<void> create(String name, FlowType type) async {
    await _ref.read(categoriesApiProvider).create(name: name, type: type);
    _refresh();
  }

  Future<void> rename(String id, String name) async {
    await _ref.read(categoriesApiProvider).update(id, {'name': name});
    _refresh();
  }

  Future<void> setActive(String id, {required bool active}) async {
    await _ref.read(categoriesApiProvider).update(id, {'is_active': active});
    _refresh();
  }

  void _refresh() {
    _ref.invalidate(manageCategoriesProvider);
    _ref.invalidate(categoriesProvider);
  }
}

final categoryActionsProvider = Provider<CategoryActions>((ref) => CategoryActions(ref));
