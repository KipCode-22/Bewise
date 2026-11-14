import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/flow_type.dart';
import '../../auth/application/auth_controller.dart';
import '../data/categories_api.dart';
import '../data/category.dart';

/// Catégories utilisables (communes + personnelles), par type. `null` = toutes.
/// Elles changent rarement : le résultat reste en mémoire tant que l'utilisateur est le même.
final categoriesProvider = FutureProvider.family<List<Category>, FlowType?>((ref, type) async {
  ref.watch(authControllerProvider.select((session) => session.value?.id));
  return ref.read(categoriesApiProvider).list(type: type);
});
