import 'package:intl/intl.dart';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Format attendu par l'API : AAAA-MM-JJ.
String formatApiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseApiDate(String value) {
  final parts = value.split('-');
  return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
}

String formatLongDate(DateTime d, String locale) => DateFormat.yMMMMd(locale).format(d);

/// Nombre de jours entre aujourd'hui et la date donnée (négatif si dépassée).
int daysFromToday(DateTime target) =>
    dateOnly(target).difference(dateOnly(DateTime.now())).inDays;
