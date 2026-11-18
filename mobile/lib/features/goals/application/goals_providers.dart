import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../transactions/application/transaction_providers.dart';
import '../data/goals_api.dart';
import '../data/savings_goal.dart';

/// Tous les objectifs (actifs d'abord, puis archivés).
final goalsProvider = FutureProvider<List<SavingsGoal>>((ref) async {
  ref.watch(authControllerProvider.select((session) => session.value?.id));
  return ref.read(goalsApiProvider).list(includeArchived: true);
});

/// Un objectif avec son historique de mises de côté.
final goalDetailProvider = FutureProvider.family<SavingsGoal, String>((ref, id) async {
  return ref.read(goalsApiProvider).get(id);
});

/// Actions sur les objectifs. Mettre de l'argent de côté, archiver ou supprimer un objectif change la somme
/// réservée, donc le budget du jour : chaque action recharge aussi les chiffres.
class GoalActions {
  GoalActions(this._ref);

  final Ref _ref;

  GoalsApi get _api => _ref.read(goalsApiProvider);

  Future<void> create(Map<String, dynamic> body) async {
    await _api.create(body);
    _refresh();
  }

  Future<void> update(String id, Map<String, dynamic> changes) async {
    await _api.update(id, changes);
    _refresh();
  }

  Future<void> setArchived(String id, {required bool archived}) =>
      update(id, {'status': archived ? 'ARCHIVED' : 'ACTIVE'});

  Future<void> delete(String id) async {
    await _api.delete(id);
    _refresh();
  }

  Future<void> contribute(
    String id, {
    required ContributionKind kind,
    required String amount,
    required String idempotencyKey,
    DateTime? contributedOn,
    String? note,
  }) async {
    await _api.contribute(
      id,
      kind: kind,
      amount: amount,
      idempotencyKey: idempotencyKey,
      contributedOn: contributedOn,
      note: note,
    );
    _refresh();
  }

  void _refresh() {
    _ref.invalidate(goalsProvider);
    _ref.invalidate(goalDetailProvider);
    refreshMoneyData(_ref);
  }
}

final goalActionsProvider = Provider<GoalActions>((ref) => GoalActions(ref));
