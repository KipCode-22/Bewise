import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/formatters.dart' as fmt;
import '../../auth/application/auth_controller.dart';
import 'profile_controller.dart';

/// Nom à afficher dans la salutation : le `display_name` du profil s'il est renseigné,
/// sinon la partie de l'email avant le @ (avec une majuscule).
String resolveDisplayName({String? displayName, required String email}) {
  final name = displayName?.trim();
  if (name != null && name.isNotEmpty) return name;
  return fmt.displayName(email);
}

/// null tant que personne n'est connecté.
final greetingNameProvider = Provider<String?>((ref) {
  final user = ref.watch(authControllerProvider).value;
  if (user == null) return null;
  final profileName = ref.watch(profileControllerProvider.select((profile) => profile.value?.displayName));
  return resolveDisplayName(displayName: profileName, email: user.email);
});
