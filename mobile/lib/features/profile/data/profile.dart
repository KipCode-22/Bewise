class Profile {
  const Profile({
    required this.situation,
    required this.currency,
    required this.language,
    required this.onboardingCompleted,
    this.displayName,
    this.openingBalance,
    this.openingBalanceDate,
    this.nextIncomeDate,
    this.debtsQuestionAnswered = true,
  });

  /// Nom choisi par l'utilisateur (facultatif, 60 caractères au plus).
  final String? displayName;
  final String? situation;
  final String currency;
  final String language;
  final bool onboardingCompleted;

  /// Montant gardé sous forme de texte ("150000.00") : pas d'arrondi flottant.
  final String? openingBalance;
  final DateTime? openingBalanceDate;
  final DateTime? nextIncomeDate;

  /// La question « Avez-vous des emprunts en cours ? » a-t-elle reçu une réponse ? Tant que non, l'application la
  /// pose (y compris aux comptes créés avant l'étape 6). Absent de la réponse (serveur plus ancien) : on ne la pose pas.
  final bool debtsQuestionAnswered;

  factory Profile.fromJson(Map<String, dynamic> json) {
    DateTime? date(Object? value) => value == null ? null : DateTime.parse(value as String);
    return Profile(
      displayName: json['display_name'] as String?,
      situation: json['situation'] as String?,
      currency: json['currency'] as String,
      language: json['language'] as String,
      onboardingCompleted: json['onboarding_completed'] as bool,
      openingBalance: json['opening_balance']?.toString(),
      openingBalanceDate: date(json['opening_balance_date']),
      nextIncomeDate: date(json['next_income_date']),
      debtsQuestionAnswered: json['debts_question_answered'] as bool? ?? true,
    );
  }
}
