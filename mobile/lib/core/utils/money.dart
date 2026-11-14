import 'package:intl/intl.dart';

/// Les montants arrivent du serveur sous forme de texte ("150000.00").
/// Le mobile ne fait que les AFFICHER : tous les calculs restent côté serveur.

String currencyLabel(String code) => code == 'XAF' ? 'FCFA' : code;

String formatMoney(double value, {required String currency, required String locale}) {
  final hasDecimals = value != value.roundToDouble();
  final formatter = NumberFormat.decimalPatternDigits(
    locale: locale,
    decimalDigits: hasDecimals ? 2 : 0,
  );
  return '${formatter.format(value)} ${currencyLabel(currency)}';
}

/// Nettoie une saisie ("150 000" devient "150000"). Renvoie null si ce n'est pas un montant entier valide.
String? normalizeAmountInput(String input) {
  final cleaned = input.replaceAll(RegExp(r'[\s\u00A0\u202F]'), '');
  return RegExp(r'^\d{1,13}$').hasMatch(cleaned) ? cleaned : null;
}
