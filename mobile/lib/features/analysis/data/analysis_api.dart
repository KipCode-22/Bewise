import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import 'analysis.dart';

abstract class AnalysisApi {
  Future<Analysis> fetch();
}

class HttpAnalysisApi implements AnalysisApi {
  HttpAnalysisApi(this._dio);

  final Dio _dio;

  @override
  Future<Analysis> fetch() => guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>('/analysis', queryParameters: {'as_of': toIsoDate(today())});
        return Analysis.fromJson(response.data!);
      });
}

final analysisApiProvider = Provider<AnalysisApi>((ref) => HttpAnalysisApi(ref.watch(apiClientProvider)));
