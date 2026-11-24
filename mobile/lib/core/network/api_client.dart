import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../config/server_address.dart';
import '../storage/token_storage.dart';
import 'auth_interceptor.dart';

/// Signal « la session a expiré » : l'intercepteur le déclenche, AuthController l'écoute.
/// Cela évite que la couche réseau dépende de la couche authentification.
class SessionExpiredSignal extends Notifier<int> {
  @override
  int build() => 0;

  void fire() => state = state + 1;
}

final sessionExpiredSignalProvider = NotifierProvider<SessionExpiredSignal, int>(SessionExpiredSignal.new);

Dio buildApiClient({
  required String baseUrl,
  required TokenStorage storage,
  required void Function() onSessionExpired,
  HttpClientAdapter? adapter,
}) {
  BaseOptions options() => BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 15),
        headers: {'Accept': 'application/json'},
      );

  final plain = Dio(options());
  final dio = Dio(options());
  if (adapter != null) {
    plain.httpClientAdapter = adapter;
    dio.httpClientAdapter = adapter;
  }
  dio.interceptors.add(
    AuthInterceptor(storage: storage, plainDio: plain, onSessionExpired: onSessionExpired),
  );
  return dio;
}

final apiClientProvider = Provider<Dio>((ref) {
  return buildApiClient(
    // Recréé quand l'adresse du serveur change (écran de connexion > Serveur).
    baseUrl: '${ref.watch(serverAddressProvider)}${AppConfig.apiPrefix}',
    storage: ref.watch(tokenStorageProvider),
    onSessionExpired: () => ref.read(sessionExpiredSignalProvider.notifier).fire(),
  );
});
