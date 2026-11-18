import '../../transactions/data/transaction.dart';

enum ChargeFrequency {
  once('ONCE'),
  weekly('WEEKLY'),
  monthly('MONTHLY'),
  quarterly('QUARTERLY'),
  yearly('YEARLY');

  const ChargeFrequency(this.api);

  final String api;

  static ChargeFrequency fromApi(String value) =>
      ChargeFrequency.values.firstWhere((f) => f.api == value, orElse: () => ChargeFrequency.monthly);
}

/// Où en est l'échéance d'une charge, pour choisir son affichage.
enum DueState { overdue, today, soon, later, paused }

int _daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// Une charge à payer régulièrement (loyer, abonnement...) ou une seule fois (frais de scolarité).
/// `nextDueDate` est la PROCHAINE échéance non traitée : la payer ou la passer la fait avancer.
class RecurringCharge {
  const RecurringCharge({
    required this.id,
    required this.name,
    required this.amount,
    required this.frequency,
    required this.nextDueDate,
    required this.isActive,
    this.category,
    this.description,
  });

  final String id;
  final String name;

  /// Texte ("50000.00") : le mobile ne calcule jamais d'argent.
  final String amount;
  final ChargeFrequency frequency;
  final DateTime nextDueDate;
  final bool isActive;
  final CategoryRef? category;
  final String? description;

  /// Jours avant l'échéance (négatif si elle est dépassée).
  int daysUntilDue(DateTime now) => _daysBetween(now, nextDueDate);

  DueState dueState(DateTime now) {
    if (!isActive) return DueState.paused;
    final days = daysUntilDue(now);
    if (days < 0) return DueState.overdue;
    if (days == 0) return DueState.today;
    return days <= 7 ? DueState.soon : DueState.later;
  }

  factory RecurringCharge.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    return RecurringCharge(
      id: json['id'] as String,
      name: json['name'] as String,
      amount: json['amount'].toString(),
      frequency: ChargeFrequency.fromApi(json['frequency'] as String),
      nextDueDate: DateTime.parse(json['next_due_date'] as String),
      isActive: json['is_active'] as bool? ?? true,
      category: category == null ? null : CategoryRef.fromJson(category as Map<String, dynamic>),
      description: json['description'] as String?,
    );
  }
}
