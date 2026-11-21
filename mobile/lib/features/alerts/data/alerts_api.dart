import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import 'app_alert.dart';

abstract class AlertsApi {
  /// Alertes actuelles, les plus graves d'abord. Les alertes masquées ne sont renvoyées que sur demande.
  Future<List<AppAlert>> list({bool includeDismissed = false});

  /// Masque une alerte. Répéter l'appel ne change rien.
  Future<void> dismiss(String key);
}

class HttpAlertsApi implements AlertsApi {
  HttpAlertsApi(this._dio);

  final Dio _dio;

  /// On envoie la date locale du téléphone (as_of) : « aujourd'hui » dépend du fuseau de l'utilisateur.
  @override
  Future<List<AppAlert>> list({bool includeDismissed = false}) => guardApi(() async {
        final response = await _dio.get<List<dynamic>>(
          '/alerts',
          queryParameters: {'as_of': toIsoDate(today()), if (includeDismissed) 'include_dismissed': true},
        );
        return response.data!.map((item) => AppAlert.fromJson(item as Map<String, dynamic>)).toList();
      });

  @override
  Future<void> dismiss(String key) => guardApi(() async {
        await _dio.post<void>('/alerts/dismiss', data: {'key': key});
      });
}

final alertsApiProvider = Provider<AlertsApi>((ref) => HttpAlertsApi(ref.watch(apiClientProvider)));
