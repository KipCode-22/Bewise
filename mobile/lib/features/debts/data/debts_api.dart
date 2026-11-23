import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import 'debt.dart';

abstract class DebtsApi {
  /// Dettes et créances, soldées comprises : en retard d'abord, puis par prochaine échéance.
  Future<List<Debt>> list();

  /// Détail : échéancier avec l'état de chaque échéance, historique des remboursements.
  Future<Debt> get(String id);

  /// La clé d'idempotence évite une seconde dette si le réseau coupe après l'envoi.
  Future<Debt> create(Map<String, dynamic> body, {required String idempotencyKey});

  /// Modification partielle (`null` efface le taux, la note, la date limite d'un remboursement souple).
  Future<Debt> update(String id, Map<String, dynamic> changes);

  /// Change le mode de remboursement et/ou l'échéancier : {repayment_mode, due_date?, schedule?}.
  Future<Debt> replaceSchedule(String id, Map<String, dynamic> body);

  Future<void> delete(String id);

  /// Enregistre un remboursement. Aucune opération (revenu ou dépense) n'est créée.
  Future<Debt> addPayment(
    String id, {
    required String capital,
    required String interest,
    required String idempotencyKey,
    DateTime? paidOn,
    String? note,
  });

  /// Annule un remboursement saisi par erreur.
  Future<Debt> deletePayment(String id, String paymentId);

  /// Avalanche contre boule de neige. Avec un budget mensuel, le serveur simule mois par mois.
  Future<StrategyComparison> strategy({String? monthlyBudget});
}

class HttpDebtsApi implements DebtsApi {
  HttpDebtsApi(this._dio);

  final Dio _dio;

  @override
  Future<List<Debt>> list() => guardApi(() async {
        final response = await _dio.get<List<dynamic>>('/debts');
        return response.data!.map((item) => Debt.fromJson(item as Map<String, dynamic>)).toList();
      });

  @override
  Future<Debt> get(String id) => guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>('/debts/$id');
        return Debt.fromJson(response.data!);
      });

  @override
  Future<Debt> create(Map<String, dynamic> body, {required String idempotencyKey}) => guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '/debts',
          data: body,
          options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        );
        return Debt.fromJson(response.data!);
      });

  @override
  Future<Debt> update(String id, Map<String, dynamic> changes) => guardApi(() async {
        final response = await _dio.patch<Map<String, dynamic>>('/debts/$id', data: changes);
        return Debt.fromJson(response.data!);
      });

  @override
  Future<Debt> replaceSchedule(String id, Map<String, dynamic> body) => guardApi(() async {
        final response = await _dio.put<Map<String, dynamic>>('/debts/$id/schedule', data: body);
        return Debt.fromJson(response.data!);
      });

  @override
  Future<void> delete(String id) => guardApi(() async {
        await _dio.delete<void>('/debts/$id');
      });

  @override
  Future<Debt> addPayment(
    String id, {
    required String capital,
    required String interest,
    required String idempotencyKey,
    DateTime? paidOn,
    String? note,
  }) =>
      guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '/debts/$id/payments',
          data: {
            'capital': capital,
            'interest': interest,
            if (paidOn != null) 'paid_on': toIsoDate(paidOn),
            if (note != null) 'note': note,
          },
          options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        );
        return Debt.fromJson(response.data!);
      });

  @override
  Future<Debt> deletePayment(String id, String paymentId) => guardApi(() async {
        final response = await _dio.delete<Map<String, dynamic>>('/debts/$id/payments/$paymentId');
        return Debt.fromJson(response.data!);
      });

  @override
  Future<StrategyComparison> strategy({String? monthlyBudget}) => guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>(
          '/debts/strategy',
          queryParameters: {'monthly_budget': ?monthlyBudget},
        );
        return StrategyComparison.fromJson(response.data!);
      });
}

final debtsApiProvider = Provider<DebtsApi>((ref) => HttpDebtsApi(ref.watch(apiClientProvider)));
