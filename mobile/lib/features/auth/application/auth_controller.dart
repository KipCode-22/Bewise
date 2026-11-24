import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/token_storage.dart';
import '../data/auth_api.dart';
import '../data/auth_models.dart';

/// État de la session :
///   chargement           -> on vérifie s'il existe une session (écran de démarrage)
///   erreur               -> réseau indisponible au démarrage (bouton « Réessayer »)
///   donnée null          -> déconnecté
///   donnée SessionUser   -> connecté
///
/// Important : login() ne met PAS l'état en « chargement » (le routeur renverrait vers l'écran
/// de démarrage). Le spinner du bouton est géré localement par l'écran.
class AuthController extends AsyncNotifier<SessionUser?> {
  @override
  Future<SessionUser?> build() async {
    // L'intercepteur réseau signale qu'il n'est plus possible de renouveler la session.
    ref.listen<int>(sessionExpiredSignalProvider, (_, __) {
      state = const AsyncData<SessionUser?>(null);
    });

    final storage = ref.read(tokenStorageProvider);
    final access = await storage.readAccessToken();
    final refresh = await storage.readRefreshToken();
    if (access == null && refresh == null) return null;

    try {
      return await ref.read(authApiProvider).me();
    } on ApiException catch (e) {
      if (e.isNetwork) rethrow; // on garde les jetons : l'utilisateur réessaiera
      await storage.clear();
      return null;
    }
  }

  Future<void> login(String email, String password, {String? otp}) async {
    final api = ref.read(authApiProvider);
    final tokens = await api.login(email.trim(), password, otp: otp);
    await ref.read(tokenStorageProvider).save(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken);
    final user = await api.me();
    state = AsyncData<SessionUser?>(user);
  }

  /// Changer son mot de passe en restant connecté : le serveur coupe les autres sessions et donne de nouveaux jetons.
  Future<void> changePassword({String? currentPassword, String? code, required String newPassword}) async {
    final tokens = await ref
        .read(authApiProvider)
        .changePassword(currentPassword: currentPassword, code: code, newPassword: newPassword);
    await ref.read(tokenStorageProvider).save(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken);
  }

  Future<void> register(String email, String password) async {
    await ref.read(authApiProvider).register(email.trim(), password);
    await login(email, password);
  }

  Future<void> logout() async {
    final storage = ref.read(tokenStorageProvider);
    final refresh = await storage.readRefreshToken();
    if (refresh != null) {
      try {
        await ref.read(authApiProvider).logout(refresh);
      } on ApiException {
        // Hors ligne : on se déconnecte quand même localement.
      }
    }
    await storage.clear();
    state = const AsyncData<SessionUser?>(null);
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, SessionUser?>(AuthController.new);
