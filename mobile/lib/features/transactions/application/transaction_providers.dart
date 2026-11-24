import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../analysis/application/analysis_providers.dart';
import '../../auth/application/auth_controller.dart';
import '../../alerts/application/alerts_providers.dart';
import '../../dashboard/application/dashboard_providers.dart';
import '../../forecasts/application/forecast_providers.dart';
import '../../income/application/income_providers.dart';
import '../../profile/application/profile_controller.dart';
import '../data/transaction.dart';
import '../data/transactions_api.dart';

const transactionPageSize = 30;

/// Devise d'affichage : celle du profil.
final currencyProvider = Provider<String>((ref) {
  return ref.watch(profileControllerProvider.select((profile) => profile.value?.currency)) ?? 'XAF';
});

/// Solde calculé par le serveur. Se recharge quand l'utilisateur change ou après une modification.
final balanceProvider = FutureProvider<Balance?>((ref) async {
  final userId = ref.watch(authControllerProvider.select((session) => session.value?.id));
  if (userId == null) return null;
  return ref.read(transactionsApiProvider).balance();
});

/// Les 5 dernières opérations (accueil).
final recentTransactionsProvider = FutureProvider<List<Transaction>>((ref) async {
  final userId = ref.watch(authControllerProvider.select((session) => session.value?.id));
  if (userId == null) return const <Transaction>[];
  final page = await ref.read(transactionsApiProvider).list(const TransactionFilter(), limit: 5, offset: 0);
  return page.items;
});

class TransactionFilterController extends Notifier<TransactionFilter> {
  @override
  TransactionFilter build() {
    // Un autre utilisateur qui se connecte repart de filtres vides.
    ref.watch(authControllerProvider.select((session) => session.value?.id));
    return const TransactionFilter();
  }

  void set(TransactionFilter filter) => state = filter;
}

final transactionFilterProvider =
    NotifierProvider<TransactionFilterController, TransactionFilter>(TransactionFilterController.new);

class TransactionListState {
  const TransactionListState({required this.items, required this.total, this.isLoadingMore = false});

  final List<Transaction> items;
  final int total;
  final bool isLoadingMore;

  bool get hasMore => items.length < total;

  TransactionListState copyWith({List<Transaction>? items, int? total, bool? isLoadingMore}) =>
      TransactionListState(
        items: items ?? this.items,
        total: total ?? this.total,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      );
}

/// Historique paginé. Il « regarde » le filtre : dès que le filtre change, la liste repart de zéro.
class TransactionListController extends AsyncNotifier<TransactionListState> {
  @override
  Future<TransactionListState> build() async {
    final userId = ref.watch(authControllerProvider.select((session) => session.value?.id));
    final filter = ref.watch(transactionFilterProvider);
    if (userId == null) return const TransactionListState(items: [], total: 0);

    final page = await ref.read(transactionsApiProvider).list(filter, limit: transactionPageSize, offset: 0);
    return TransactionListState(items: page.items, total: page.total);
  }

  /// Charge la page suivante quand l'utilisateur approche de la fin de la liste.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || current.isLoadingMore || !current.hasMore) return;

    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final page = await ref
          .read(transactionsApiProvider)
          .list(ref.read(transactionFilterProvider), limit: transactionPageSize, offset: current.items.length);
      state = AsyncData(
        current.copyWith(items: [...current.items, ...page.items], total: page.total, isLoadingMore: false),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(isLoadingMore: false)); // on réessaiera au prochain défilement
    }
  }
}

final transactionListProvider =
    AsyncNotifierProvider<TransactionListController, TransactionListState>(TransactionListController.new);

/// Les actions qui MODIFIENT des opérations. Après chacune, tout ce qui en dépend est rechargé :
/// le serveur recalcule le solde, l'écran n'invente rien.
/// Recharge tout ce qui dépend des opérations et des charges : solde, tableau de bord, budget, listes.
/// Appelée après chaque ajout, modification, suppression ou paiement.
void refreshMoneyData(Ref ref) {
  ref.invalidate(balanceProvider);
  ref.invalidate(dashboardProvider);
  ref.invalidate(currentDashboardProvider);
  ref.invalidate(alertsProvider);
  ref.invalidate(forecastProvider);
  ref.invalidate(analysisProvider);
  ref.invalidate(incomeInsightsProvider);
  ref.invalidate(recentTransactionsProvider);
  ref.invalidate(transactionListProvider);
}

class TransactionActions {
  TransactionActions(this._ref);

  final Ref _ref;

  TransactionsApi get _api => _ref.read(transactionsApiProvider);

  Future<Transaction> create(Map<String, dynamic> body, {required String idempotencyKey}) async {
    final transaction = await _api.create(body, idempotencyKey: idempotencyKey);
    _refresh();
    return transaction;
  }

  Future<Transaction> update(String id, Map<String, dynamic> changes) async {
    final transaction = await _api.update(id, changes);
    _refresh();
    return transaction;
  }

  Future<void> delete(String id) async {
    await _api.delete(id);
    _refresh();
  }

  void _refresh() => refreshMoneyData(_ref);
}

final transactionActionsProvider = Provider<TransactionActions>((ref) => TransactionActions(ref));
