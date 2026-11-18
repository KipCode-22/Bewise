import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import 'savings_goal.dart';

abstract class GoalsApi {
  /// Les objectifs actifs d'abord (par priorité, puis échéance) ; archivés seulement sur demande.
  Future<List<SavingsGoal>> list({bool includeArchived = false});

  /// Détail avec l'historique des mises de côté.
  Future<SavingsGoal> get(String id);

  Future<SavingsGoal> create(Map<String, dynamic> body);

  /// Modification partielle (`deadline: null` efface l'échéance). `status: ARCHIVED` libère les sommes réservées.
  Future<SavingsGoal> update(String id, Map<String, dynamic> changes);

  Future<void> delete(String id);

  /// Met de l'argent de côté, ou en reprend. La clé d'idempotence évite le doublon en cas de nouvelle tentative.
  Future<SavingsGoal> contribute(
    String id, {
    required ContributionKind kind,
    required String amount,
    required String idempotencyKey,
    DateTime? contributedOn,
    String? note,
  });
}

class HttpGoalsApi implements GoalsApi {
  HttpGoalsApi(this._dio);

  final Dio _dio;

  @override
  Future<List<SavingsGoal>> list({bool includeArchived = false}) => guardApi(() async {
        final response = await _dio.get<List<dynamic>>(
          '/goals',
          queryParameters: {if (includeArchived) 'include_archived': true},
        );
        return response.data!.map((item) => SavingsGoal.fromJson(item as Map<String, dynamic>)).toList();
      });

  @override
  Future<SavingsGoal> get(String id) => guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>('/goals/$id');
        return SavingsGoal.fromJson(response.data!);
      });

  @override
  Future<SavingsGoal> create(Map<String, dynamic> body) => guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>('/goals', data: body);
        return SavingsGoal.fromJson(response.data!);
      });

  @override
  Future<SavingsGoal> update(String id, Map<String, dynamic> changes) => guardApi(() async {
        final response = await _dio.patch<Map<String, dynamic>>('/goals/$id', data: changes);
        return SavingsGoal.fromJson(response.data!);
      });

  @override
  Future<void> delete(String id) => guardApi(() async {
        await _dio.delete<void>('/goals/$id');
      });

  @override
  Future<SavingsGoal> contribute(
    String id, {
    required ContributionKind kind,
    required String amount,
    required String idempotencyKey,
    DateTime? contributedOn,
    String? note,
  }) =>
      guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '/goals/$id/contributions',
          data: {
            'kind': kind.api,
            'amount': amount,
            if (contributedOn != null) 'contributed_on': toIsoDate(contributedOn),
            if (note != null) 'note': note,
          },
          options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        );
        return SavingsGoal.fromJson(response.data!);
      });
}

final goalsApiProvider = Provider<GoalsApi>((ref) => HttpGoalsApi(ref.watch(apiClientProvider)));
