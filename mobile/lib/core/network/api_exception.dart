import 'package:dio/dio.dart';

/// Erreur renvoyée par l'API (ou réseau indisponible), indépendante de la bibliothèque HTTP.
class ApiException implements Exception {
  const ApiException({this.statusCode, this.detail, this.isNetwork = false, this.code, this.retryAfter});

  final int? statusCode;
  final String? detail;
  final bool isNetwork;

  /// Code lisible par l'application (ex. OTP_REQUIRED, TOO_MANY_ATTEMPTS), quand le serveur en donne un.
  final String? code;

  /// Délai avant de pouvoir réessayer (en-tête Retry-After d'une réponse 429).
  final Duration? retryAfter;

  factory ApiException.fromDio(DioException error) {
    final response = error.response;
    if (response == null) return const ApiException(isNetwork: true);
    final data = response.data;
    String? detail;
    String? code;
    if (data is Map && data['detail'] is String) detail = data['detail'] as String;
    if (data is Map && data['code'] is String) code = data['code'] as String;
    final seconds = int.tryParse(response.headers.value('retry-after') ?? '');
    return ApiException(
      statusCode: response.statusCode,
      detail: detail,
      code: code,
      retryAfter: seconds == null ? null : Duration(seconds: seconds),
    );
  }

  @override
  String toString() => 'ApiException(status: $statusCode, code: $code, network: $isNetwork, detail: $detail)';
}

/// Exécute un appel HTTP et convertit les erreurs Dio en ApiException.
Future<T> guardApi<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
}
