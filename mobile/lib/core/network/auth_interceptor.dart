import 'package:dio/dio.dart';

import '../storage/token_storage.dart';

/// Ajoute le jeton d'accès à chaque requête et le renouvelle automatiquement en cas de 401.
///
/// QueuedInterceptor : les erreurs sont traitées une par une. Si dix requêtes échouent en même
/// temps parce que le jeton a expiré, une seule renouvelle le jeton ; les autres réutilisent le nouveau.
/// (Indispensable : le refresh token ne sert qu'une fois, le serveur le fait tourner à chaque usage.)
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required this.storage,
    required this.plainDio,
    required this.onSessionExpired,
  });

  final TokenStorage storage;

  /// Client sans intercepteur, pour le renouvellement et la relance (évite les boucles).
  final Dio plainDio;
  final void Function() onSessionExpired;

  /// Routes de connexion (sans jeton d'accès). Les routes /auth/2fa concernent l'utilisateur connecté : elles en ont un.
  static bool _isAuthEndpoint(String path) => path.startsWith('/auth/') && !path.startsWith('/auth/2fa');

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (!_isAuthEndpoint(options.path)) {
      final token = await storage.readAccessToken();
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    if (err.response?.statusCode != 401 || _isAuthEndpoint(options.path)) {
      handler.next(err);
      return;
    }

    String? token;
    try {
      token = await _obtainFreshToken(options);
    } on DioException {
      handler.next(err); // réseau coupé pendant le renouvellement : on garde la session
      return;
    }

    if (token == null) {
      await storage.clear();
      onSessionExpired();
      handler.next(err);
      return;
    }

    try {
      options.headers['Authorization'] = 'Bearer $token';
      handler.resolve(await plainDio.fetch(options));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }

  /// Renvoie un jeton d'accès valide, ou null si la session est définitivement terminée.
  Future<String?> _obtainFreshToken(RequestOptions failed) async {
    final current = await storage.readAccessToken();
    // Une requête précédente a déjà renouvelé le jeton pendant que celle-ci attendait.
    if (current != null && failed.headers['Authorization'] != 'Bearer $current') return current;

    final refreshToken = await storage.readRefreshToken();
    if (refreshToken == null) return null;

    try {
      final response = await plainDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      final body = response.data!;
      final access = body['access_token'] as String;
      await storage.save(accessToken: access, refreshToken: body['refresh_token'] as String);
      return access;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) return null; // refresh token refusé : session terminée
      rethrow;
    }
  }
}
