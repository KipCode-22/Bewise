import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/profile.dart';
import '../data/profile_api.dart';

/// Profil de l'utilisateur connecté. Se recharge tout seul quand l'utilisateur change
/// (connexion / déconnexion) car il « regarde » l'état de la session.
class ProfileController extends AsyncNotifier<Profile?> {
  @override
  Future<Profile?> build() async {
    final userId = ref.watch(authControllerProvider.select((session) => session.value?.id));
    if (userId == null) return null;
    return ref.read(profileApiProvider).fetch();
  }

  /// Envoie uniquement les champs modifiés (PATCH) et met l'état à jour avec la réponse du serveur.
  Future<void> save(Map<String, dynamic> changes) async {
    final updated = await ref.read(profileApiProvider).update(changes);
    state = AsyncData<Profile?>(updated);
  }
}

final profileControllerProvider = AsyncNotifierProvider<ProfileController, Profile?>(ProfileController.new);

/// Langue de l'interface : celle du profil si connecté, sinon celle du téléphone (français par défaut).
final appLocaleProvider = Provider<Locale>((ref) {
  final language = ref.watch(profileControllerProvider.select((profile) => profile.value?.language));
  if (language != null) return Locale(language);
  final device = PlatformDispatcher.instance.locale.languageCode;
  return Locale(device == 'en' ? 'en' : 'fr');
});
