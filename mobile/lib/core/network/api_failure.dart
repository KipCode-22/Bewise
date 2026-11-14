import 'package:dio/dio.dart';

enum FailureKind { network, unauthorized, forbidden, notFound, conflict, badRequest, validation, server, unknown }

/// Erreur d'API traduite en catégorie. L'écran choisit ensuite le message
/// dans la langue de l'utilisateur (on n'affiche jamais le texte brut du serveur).
class ApiFailure implements Exception {
  const ApiFailure(this.kind);

  final FailureKind kind;

  factory ApiFailure.fromDio(DioException error) {
    final status = error.response?.statusCode;
    if (status == null) return const ApiFailure(FailureKind.network);
    if (status == 400) return const ApiFailure(FailureKind.badRequest);
    if (status == 401) return const ApiFailure(FailureKind.unauthorized);
    if (status == 403) return const ApiFailure(FailureKind.forbidden);
    if (status == 404) return const ApiFailure(FailureKind.notFound);
    if (status == 409) return const ApiFailure(FailureKind.conflict);
    if (status == 422) return const ApiFailure(FailureKind.validation);
    if (status >= 500) return const ApiFailure(FailureKind.server);
    return const ApiFailure(FailureKind.unknown);
  }

  @override
  String toString() => 'ApiFailure($kind)';
}

/// Exécute un appel réseau et convertit les erreurs Dio en ApiFailure.
Future<T> guardApi<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on DioException catch (e) {
    throw ApiFailure.fromDio(e);
  }
}
