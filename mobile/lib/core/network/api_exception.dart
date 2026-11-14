import 'package:dio/dio.dart';

/// Erreur renvoyée par l'API (ou réseau indisponible), indépendante de la bibliothèque HTTP.
class ApiException implements Exception {
  const ApiException({this.statusCode, this.detail, this.isNetwork = false});

  final int? statusCode;
  final String? detail;
  final bool isNetwork;

  factory ApiException.fromDio(DioException error) {
    final response = error.response;
    if (response == null) return const ApiException(isNetwork: true);
    final data = response.data;
    String? detail;
    if (data is Map && data['detail'] is String) detail = data['detail'] as String;
    return ApiException(statusCode: response.statusCode, detail: detail);
  }

  @override
  String toString() => 'ApiException(status: $statusCode, network: $isNetwork, detail: $detail)';
}

/// Exécute un appel HTTP et convertit les erreurs Dio en ApiException.
Future<T> guardApi<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
}
