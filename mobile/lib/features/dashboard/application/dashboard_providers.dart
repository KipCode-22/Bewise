import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/formatters.dart';
import '../../auth/application/auth_controller.dart';
import '../data/dashboard.dart';
import '../data/dashboard_api.dart';

/// Mois affiché (1er jour du mois). Repart du mois en cours pour chaque nouvel utilisateur.
class DashboardMonthController extends Notifier<DateTime> {
  @override
  DateTime build() {
    ref.watch(authControllerProvider.select((session) => session.value?.id));
    final now = today();
    return DateTime(now.year, now.month);
  }

  bool get isCurrent {
    final now = today();
    return state.year == now.year && state.month == now.month;
  }

  void previous() => state = DateTime(state.year, state.month - 1);

  /// Pas de mois futur : il n'y a encore rien à y voir.
  void next() {
    if (!isCurrent) state = DateTime(state.year, state.month + 1);
  }
}

final dashboardMonthProvider = NotifierProvider<DashboardMonthController, DateTime>(DashboardMonthController.new);

/// Tableau de bord du mois affiché, calculé par le serveur.
final dashboardProvider = FutureProvider<Dashboard?>((ref) async {
  final userId = ref.watch(authControllerProvider.select((session) => session.value?.id));
  if (userId == null) return null;
  final month = ref.watch(dashboardMonthProvider);
  return ref.read(dashboardApiProvider).fetch(month: month);
});

/// Tableau de bord du mois EN COURS, indépendant du mois affiché sur l'accueil : l'onglet Budget
/// parle toujours d'aujourd'hui, même si l'utilisateur consulte un ancien mois ailleurs.
final currentDashboardProvider = FutureProvider<Dashboard?>((ref) async {
  final userId = ref.watch(authControllerProvider.select((session) => session.value?.id));
  if (userId == null) return null;
  final now = today();
  return ref.read(dashboardApiProvider).fetch(month: DateTime(now.year, now.month));
});
