import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../transactions/application/transaction_providers.dart';
import '../data/recurring_api.dart';
import '../data/recurring_charge.dart';

/// Toutes les charges de l'utilisateur (actives d'abord, puis suspendues).
final recurringChargesProvider = FutureProvider<List<RecurringCharge>>((ref) async {
  ref.watch(authControllerProvider.select((session) => session.value?.id));
  return ref.read(recurringApiProvider).list(includeInactive: true);
});

/// Actions sur les charges. Chaque changement recharge la liste ET les chiffres : payer crée une dépense
/// (solde, historique), et toute modification change les charges déduites du budget du jour.
class RecurringActions {
  RecurringActions(this._ref);

  final Ref _ref;

  RecurringApi get _api => _ref.read(recurringApiProvider);

  Future<void> create(Map<String, dynamic> body) async {
    await _api.create(body);
    _refresh();
  }

  Future<void> update(String id, Map<String, dynamic> changes) async {
    await _api.update(id, changes);
    _refresh();
  }

  Future<void> setActive(String id, {required bool active}) => update(id, {'is_active': active});

  Future<void> delete(String id) async {
    await _api.delete(id);
    _refresh();
  }

  /// `amount` et `paidOn` ne sont envoyés que s'ils diffèrent des valeurs par défaut du serveur.
  Future<void> pay(RecurringCharge charge, {String? amount, DateTime? paidOn}) async {
    await _api.pay(charge.id, occurrenceDate: charge.nextDueDate, amount: amount, paidOn: paidOn);
    _refresh();
  }

  Future<void> skip(RecurringCharge charge) async {
    await _api.skip(charge.id, occurrenceDate: charge.nextDueDate);
    _refresh();
  }

  void _refresh() {
    _ref.invalidate(recurringChargesProvider);
    refreshMoneyData(_ref);
  }
}

final recurringActionsProvider = Provider<RecurringActions>((ref) => RecurringActions(ref));
