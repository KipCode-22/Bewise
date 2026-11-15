import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

String toIsoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

DateTime today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

String formatDate(DateTime date, Locale locale) {
  try {
    return DateFormat.yMMMMd(locale.toString()).format(date);
  } catch (_) {
    return toIsoDate(date); // données de langue non chargées : on affiche la date ISO
  }
}

String currencyLabel(String currency) => currency == 'XAF' ? 'FCFA' : currency;

/// Affichage uniquement (pas de calcul) : "150 000 FCFA".
String formatMoney(String? amount, String currency, Locale locale) {
  final value = double.tryParse(amount ?? '') ?? 0;
  final digits = value == value.truncateToDouble() ? 0 : 2;
  final formatter = NumberFormat.decimalPatternDigits(locale: locale.toString(), decimalDigits: digits);
  return '${formatter.format(value)} ${currencyLabel(currency)}';
}

int daysUntil(DateTime date) => DateTime(date.year, date.month, date.day).difference(today()).inDays;

String displayName(String email) {
  final local = email.split('@').first;
  if (local.isEmpty) return email;
  return local[0].toUpperCase() + local.substring(1);
}

/// Nom à afficher : celui choisi par l'utilisateur, sinon la partie de l'email avant le @.
String greetingName({String? chosenName, required String email}) {
  final chosen = chosenName?.trim() ?? '';
  return chosen.isNotEmpty ? chosen : displayName(email);
}

/// "2026-11" : format attendu par l'API pour désigner un mois.
String monthKey(DateTime date) => '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';

/// Pourcentage pour l'affichage uniquement : "50 %", "+12,5 %" (virgule en français).
String formatPct(double value, Locale locale, {bool signed = false}) {
  final base = value == value.roundToDouble() ? value.abs().toStringAsFixed(0) : value.abs().toStringAsFixed(1);
  final fr = locale.languageCode == 'fr';
  final number = fr ? base.replaceAll('.', ',') : base;
  final sign = signed ? (value > 0 ? '+' : (value < 0 ? '\u2212' : '')) : '';
  return '$sign$number${fr ? '\u00A0%' : '%'}';
}
