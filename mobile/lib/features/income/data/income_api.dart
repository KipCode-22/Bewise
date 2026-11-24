import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import 'income_insights.dart';

abstract class IncomeApi {
  Future<IncomeInsights> insights();
}

class HttpIncomeApi implements IncomeApi {
  HttpIncomeApi(this._dio);

  final Dio _dio;

  @override
  Future<IncomeInsights> insights() => guardApi(() async {
        final response =
            await _dio.get<Map<String, dynamic>>('/income/insights', queryParameters: {'as_of': toIsoDate(today())});
        return IncomeInsights.fromJson(response.data!);
      });
}

final incomeApiProvider = Provider<IncomeApi>((ref) => HttpIncomeApi(ref.watch(apiClientProvider)));
