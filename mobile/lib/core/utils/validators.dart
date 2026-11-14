final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

bool isValidEmail(String value) => _emailRegex.hasMatch(value.trim());

/// Score de robustesse de 0 à 4 (longueur, longueur forte, lettres + chiffres, symbole).
int passwordScore(String password) {
  var score = 0;
  if (password.length >= 8) score++;
  if (password.length >= 12) score++;
  if (RegExp(r'[A-Za-z]').hasMatch(password) && RegExp(r'\d').hasMatch(password)) score++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) score++;
  return score;
}

/// Normalise un montant saisi ("150 000", "1500,50") en texte "150000" / "1500.50".
/// Renvoie null si le montant est invalide. Le montant reste du TEXTE : jamais de float pour l'argent.
String? normalizeAmount(String raw) {
  final cleaned = raw.trim().replaceAll(RegExp(r'\s'), '').replaceAll(',', '.');
  return RegExp(r'^\d{1,13}(\.\d{1,2})?$').hasMatch(cleaned) ? cleaned : null;
}
