import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import 'dashboard.dart';

abstract class DashboardApi {
  Future<Dashboard> fetch({required DateTime month});
}

class HttpDashboardApi implements DashboardApi {
  HttpDashboardApi(this._dio);

  final Dio _dio;

  /// On envoie la date locale du téléphone (as_of) : le « jour » dépend du fuseau de l'utilisateur.
  @override
  Future<Dashboard> fetch({required DateTime month}) => guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>(
          '/dashboard',
          queryParameters: {'month': monthKey(month), 'as_of': toIsoDate(today())},
        );
        return Dashboard.fromJson(response.data!);
      });
}

final dashboardApiProvider = Provider<DashboardApi>((ref) => HttpDashboardApi(ref.watch(apiClientProvider)));
