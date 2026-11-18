import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import 'recurring_charge.dart';

abstract class RecurringApi {
  /// Actives d'abord, triées par échéance ; les suspendues ne sont renvoyées que sur demande.
  Future<List<RecurringCharge>> list({bool includeInactive = false});

  Future<RecurringCharge> create(Map<String, dynamic> body);

  /// Modification partielle : seuls les champs envoyés changent (`description: null` l'efface).
  Future<RecurringCharge> update(String id, Map<String, dynamic> changes);

  Future<void> delete(String id);

  /// Paie l'échéance `occurrenceDate` : le serveur crée la dépense et fait avancer la charge.
  /// Si cette échéance n'est plus la prochaine (double appui, nouvelle tentative), il répond 409.
  Future<RecurringCharge> pay(String id, {required DateTime occurrenceDate, String? amount, DateTime? paidOn});

  /// Passe l'échéance sans dépense (déjà payée ailleurs, ou annulée).
  Future<RecurringCharge> skip(String id, {required DateTime occurrenceDate});
}

class HttpRecurringApi implements RecurringApi {
  HttpRecurringApi(this._dio);

  final Dio _dio;

  @override
  Future<List<RecurringCharge>> list({bool includeInactive = false}) => guardApi(() async {
        final response = await _dio.get<List<dynamic>>(
          '/recurring-charges',
          queryParameters: {if (includeInactive) 'include_inactive': true},
        );
        return response.data!.map((item) => RecurringCharge.fromJson(item as Map<String, dynamic>)).toList();
      });

  @override
  Future<RecurringCharge> create(Map<String, dynamic> body) => guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>('/recurring-charges', data: body);
        return RecurringCharge.fromJson(response.data!);
      });

  @override
  Future<RecurringCharge> update(String id, Map<String, dynamic> changes) => guardApi(() async {
        final response = await _dio.patch<Map<String, dynamic>>('/recurring-charges/$id', data: changes);
        return RecurringCharge.fromJson(response.data!);
      });

  @override
  Future<void> delete(String id) => guardApi(() async {
        await _dio.delete<void>('/recurring-charges/$id');
      });

  @override
  Future<RecurringCharge> pay(String id, {required DateTime occurrenceDate, String? amount, DateTime? paidOn}) =>
      guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '/recurring-charges/$id/pay',
          data: {
            'occurrence_date': toIsoDate(occurrenceDate),
            if (amount != null) 'amount': amount,
            if (paidOn != null) 'paid_on': toIsoDate(paidOn),
          },
        );
        return RecurringCharge.fromJson(response.data!['charge'] as Map<String, dynamic>);
      });

  @override
  Future<RecurringCharge> skip(String id, {required DateTime occurrenceDate}) => guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '/recurring-charges/$id/skip',
          data: {'occurrence_date': toIsoDate(occurrenceDate)},
        );
        return RecurringCharge.fromJson(response.data!);
      });
}

final recurringApiProvider = Provider<RecurringApi>((ref) => HttpRecurringApi(ref.watch(apiClientProvider)));
