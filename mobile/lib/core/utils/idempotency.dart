import 'dart:math';

/// Clé aléatoire envoyée avec une création d'opération (en-tête « Idempotency-Key »).
///
/// Le formulaire en génère UNE à son ouverture et la réutilise à chaque nouvel essai :
/// si le réseau coupe après l'envoi, un second appui sur « Enregistrer » ne crée pas de doublon.
String newIdempotencyKey() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
