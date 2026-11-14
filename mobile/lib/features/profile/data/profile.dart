class Profile {
  const Profile({
    required this.situation,
    required this.currency,
    required this.language,
    required this.onboardingCompleted,
    this.openingBalance,
    this.openingBalanceDate,
    this.nextIncomeDate,
  });

  final String? situation;
  final String currency;
  final String language;
  final bool onboardingCompleted;

  /// Montant gardé sous forme de texte ("150000.00") : pas d'arrondi flottant.
  final String? openingBalance;
  final DateTime? openingBalanceDate;
  final DateTime? nextIncomeDate;

  factory Profile.fromJson(Map<String, dynamic> json) {
    DateTime? date(Object? value) => value == null ? null : DateTime.parse(value as String);
    return Profile(
      situation: json['situation'] as String?,
      currency: json['currency'] as String,
      language: json['language'] as String,
      onboardingCompleted: json['onboarding_completed'] as bool,
      openingBalance: json['opening_balance']?.toString(),
      openingBalanceDate: date(json['opening_balance_date']),
      nextIncomeDate: date(json['next_income_date']),
    );
  }
}
