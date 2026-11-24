import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_config.dart';

/// Adresse du serveur beWise, modifiable dans l'application (écran de connexion > « Serveur »).
///
/// Indispensable pour un APK installé sur un vrai téléphone : l'adresse du PC qui fait tourner le serveur
/// (ex. http://192.168.1.20:8000) n'est connue qu'au moment de l'installation. Par défaut : la valeur choisie à la
/// compilation (--dart-define=API_BASE_URL=...).

/// Où l'adresse est gardée d'un lancement à l'autre.
abstract class ServerAddressStore {
  Future<String?> read();
  Future<void> write(String? url);
}

class SecureServerAddressStore implements ServerAddressStore {
  const SecureServerAddressStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;
  static const _key = 'bewise_server_url';

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String? url) => url == null ? _storage.delete(key: _key) : _storage.write(key: _key, value: url);
}

class InMemoryServerAddressStore implements ServerAddressStore {
  InMemoryServerAddressStore([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String? url) async => value = url;
}

final serverAddressStoreProvider = Provider<ServerAddressStore>((ref) => const SecureServerAddressStore());

/// Adresse enregistrée lue au démarrage (main.dart), avant le premier écran.
final initialServerAddressProvider = Provider<String?>((ref) => null);

/// Nettoie ce que la personne a tapé : espaces, « / » final, « /api/v1 » collé par erreur, http:// oublié.
/// Renvoie null si ce n'est pas une adresse utilisable.
String? normalizeServerAddress(String input) {
  var url = input.trim();
  if (url.isEmpty) return null;
  if (!url.startsWith('http://') && !url.startsWith('https://')) url = 'http://$url';
  while (url.endsWith('/')) {
    url = url.substring(0, url.length - 1);
  }
  if (url.endsWith(AppConfig.apiPrefix)) url = url.substring(0, url.length - AppConfig.apiPrefix.length);
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return null;
  return url;
}

class ServerAddress extends Notifier<String> {
  @override
  String build() => ref.read(initialServerAddressProvider) ?? AppConfig.apiBaseUrl;

  bool get isDefault => state == AppConfig.apiBaseUrl;

  Future<void> set(String url) async {
    state = url;
    await ref.read(serverAddressStoreProvider).write(url == AppConfig.apiBaseUrl ? null : url);
  }
}

final serverAddressProvider = NotifierProvider<ServerAddress, String>(ServerAddress.new);

/// Vérifie qu'un serveur beWise répond à cette adresse (route /health). Remplaçable dans les tests.
typedef ServerCheck = Future<bool> Function(String baseUrl);

final serverCheckProvider = Provider<ServerCheck>(
  (ref) => (baseUrl) async {
    try {
      final dio = Dio(
        BaseOptions(connectTimeout: const Duration(seconds: 5), receiveTimeout: const Duration(seconds: 5)),
      );
      final response = await dio.get<Map<String, dynamic>>('$baseUrl/health');
      return response.data?['status'] == 'ok';
    } on DioException {
      return false;
    }
  },
);
