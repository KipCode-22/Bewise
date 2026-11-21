import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/alerts_api.dart';
import '../data/app_alert.dart';

/// Alertes à traiter. Le serveur les recalcule à chaque demande à partir des données réelles :
/// elles disparaissent d'elles-mêmes quand la situation change (charge payée, budget reconstitué...).
final alertsProvider = FutureProvider<List<AppAlert>>((ref) async {
  ref.watch(authControllerProvider.select((session) => session.value?.id));
  return ref.read(alertsApiProvider).list();
});

/// Nombre d'alertes pour la pastille de la cloche (0 tant qu'elles se chargent : pas de faux chiffre).
final alertCountProvider = Provider<int>((ref) => ref.watch(alertsProvider).value?.length ?? 0);

class AlertActions {
  AlertActions(this._ref);

  final Ref _ref;

  Future<void> dismiss(String key) async {
    await _ref.read(alertsApiProvider).dismiss(key);
    _ref.invalidate(alertsProvider);
  }
}

final alertActionsProvider = Provider<AlertActions>((ref) => AlertActions(ref));
