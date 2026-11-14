import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import 'transaction.dart';

/// Contrat des appels « opérations » (interface : remplaçable dans les tests).
abstract class TransactionsApi {
  Future<TransactionPage> list(TransactionFilter filter, {required int limit, required int offset});
  Future<Transaction> create(Map<String, dynamic> body, {required String idempotencyKey});
  Future<Transaction> update(String id, Map<String, dynamic> changes);
  Future<void> delete(String id);
  Future<Balance> balance();
}

class HttpTransactionsApi implements TransactionsApi {
  HttpTransactionsApi(this._dio);

  final Dio _dio;

  @override
  Future<TransactionPage> list(TransactionFilter filter, {required int limit, required int offset}) =>
      guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>(
          '/transactions',
          queryParameters: {...filter.toQuery(), 'limit': limit, 'offset': offset},
        );
        return TransactionPage.fromJson(response.data!);
      });

  @override
  Future<Transaction> create(Map<String, dynamic> body, {required String idempotencyKey}) => guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '/transactions',
          data: body,
          options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        );
        return Transaction.fromJson(response.data!);
      });

  @override
  Future<Transaction> update(String id, Map<String, dynamic> changes) => guardApi(() async {
        final response = await _dio.patch<Map<String, dynamic>>('/transactions/$id', data: changes);
        return Transaction.fromJson(response.data!);
      });

  @override
  Future<void> delete(String id) => guardApi(() async {
        await _dio.delete<void>('/transactions/$id');
      });

  @override
  Future<Balance> balance() => guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>('/transactions/balance');
        return Balance.fromJson(response.data!);
      });
}

final transactionsApiProvider =
    Provider<TransactionsApi>((ref) => HttpTransactionsApi(ref.watch(apiClientProvider)));
