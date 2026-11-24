import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import 'forecast.dart';

abstract class ForecastsApi {
  Future<Forecast> fetch();
}

class HttpForecastsApi implements ForecastsApi {
  HttpForecastsApi(this._dio);

  final Dio _dio;

  /// Date locale du téléphone (as_of), comme le tableau de bord : le « jour » dépend du fuseau.
  @override
  Future<Forecast> fetch() => guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>('/forecasts', queryParameters: {'as_of': toIsoDate(today())});
        return Forecast.fromJson(response.data!);
      });
}

final forecastsApiProvider = Provider<ForecastsApi>((ref) => HttpForecastsApi(ref.watch(apiClientProvider)));
