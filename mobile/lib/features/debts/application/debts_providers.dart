import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../profile/application/profile_controller.dart';
import '../../transactions/application/transaction_providers.dart';
import '../data/debt.dart';
import '../data/debts_api.dart';

/// Toutes les dettes et créances de l'utilisateur, soldées comprises.
final debtsProvider = FutureProvider<List<Debt>>((ref) async {
  ref.watch(authControllerProvider.select((session) => session.value?.id));
  return ref.read(debtsApiProvider).list();
});

/// Une dette ou une créance avec son échéancier et son historique.
final debtDetailProvider = FutureProvider.family<Debt, String>((ref, id) async {
  return ref.read(debtsApiProvider).get(id);
});

/// Comparaison des stratégies, pour un budget mensuel donné (texte) ou sans budget (null : ordre seulement).
final debtStrategyProvider = FutureProvider.family<StrategyComparison, String?>((ref, monthlyBudget) async {
  return ref.read(debtsApiProvider).strategy(monthlyBudget: monthlyBudget);
});

/// Actions sur les dettes. Toutes changent le solde ou le budget (emprunt, prêt, remboursement) :
/// chacune recharge aussi les chiffres de l'accueil, du budget et les alertes.
class DebtActions {
  DebtActions(this._ref);

  final Ref _ref;

  DebtsApi get _api => _ref.read(debtsApiProvider);

  Future<Debt> create(Map<String, dynamic> body, {required String idempotencyKey}) async {
    final debt = await _api.create(body, idempotencyKey: idempotencyKey);
    _refresh();
    return debt;
  }

  Future<Debt> update(String id, Map<String, dynamic> changes) async {
    final debt = await _api.update(id, changes);
    _refresh();
    return debt;
  }

  Future<Debt> replaceSchedule(String id, Map<String, dynamic> body) async {
    final debt = await _api.replaceSchedule(id, body);
    _refresh();
    return debt;
  }

  Future<void> delete(String id) async {
    await _api.delete(id);
    _refresh();
  }

  Future<Debt> addPayment(
    String id, {
    required String capital,
    required String interest,
    required String idempotencyKey,
    DateTime? paidOn,
    String? note,
  }) async {
    final debt = await _api.addPayment(
      id,
      capital: capital,
      interest: interest,
      idempotencyKey: idempotencyKey,
      paidOn: paidOn,
      note: note,
    );
    _refresh();
    return debt;
  }

  Future<Debt> deletePayment(String id, String paymentId) async {
    final debt = await _api.deletePayment(id, paymentId);
    _refresh();
    return debt;
  }

  /// Répond à « Avez-vous des emprunts en cours ? ». Met le profil à jour sans le recharger : le routeur
  /// quitte alors l'écran de la question sans repasser par l'écran de démarrage.
  Future<void> answerDebtsQuestion() =>
      _ref.read(profileControllerProvider.notifier).save({'debts_question_answered': true});

  void _refresh() {
    _ref.invalidate(debtsProvider);
    _ref.invalidate(debtDetailProvider);
    _ref.invalidate(debtStrategyProvider);
    refreshMoneyData(_ref);
  }
}

final debtActionsProvider = Provider<DebtActions>((ref) => DebtActions(ref));
