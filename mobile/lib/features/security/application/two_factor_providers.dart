import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/two_factor_api.dart';

/// Double authentification du compte connecté (null si personne n'est connecté).
final twoFactorStatusProvider = FutureProvider<TwoFactorStatus?>((ref) async {
  final userId = ref.watch(authControllerProvider.select((session) => session.value?.id));
  if (userId == null) return null;
  return ref.read(twoFactorApiProvider).status();
});
