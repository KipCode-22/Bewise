enum GoalPriority {
  low('LOW'),
  medium('MEDIUM'),
  high('HIGH');

  const GoalPriority(this.api);

  final String api;

  static GoalPriority fromApi(String value) =>
      GoalPriority.values.firstWhere((p) => p.api == value, orElse: () => GoalPriority.medium);
}

enum GoalState {
  inProgress('IN_PROGRESS'),
  reached('REACHED'),
  overdue('OVERDUE');

  const GoalState(this.api);

  final String api;

  static GoalState fromApi(String value) =>
      GoalState.values.firstWhere((s) => s.api == value, orElse: () => GoalState.inProgress);
}

enum ContributionKind {
  add('ADD'),
  withdraw('WITHDRAW');

  const ContributionKind(this.api);

  final String api;

  static ContributionKind fromApi(String value) =>
      ContributionKind.values.firstWhere((k) => k.api == value, orElse: () => ContributionKind.add);
}

double _asDouble(String? amount) => double.tryParse(amount ?? '') ?? 0;

/// Une mise de côté ou un retrait. L'historique est conservé : on corrige par une écriture inverse.
class GoalContribution {
  const GoalContribution({
    required this.id,
    required this.kind,
    required this.amount,
    required this.contributedOn,
    this.note,
  });

  final String id;
  final ContributionKind kind;

  /// Texte ("20000.00") : le mobile ne calcule jamais d'argent.
  final String amount;
  final DateTime contributedOn;
  final String? note;

  factory GoalContribution.fromJson(Map<String, dynamic> json) => GoalContribution(
        id: json['id'] as String,
        kind: ContributionKind.fromApi(json['kind'] as String),
        amount: json['amount'].toString(),
        contributedOn: DateTime.parse(json['contributed_on'] as String),
        note: json['note'] as String?,
      );
}

/// Un objectif d'épargne. Toute la progression (somme mise de côté, reste, effort conseillé) est calculée
/// par le serveur ; l'épargne est virtuelle : l'argent reste dans le solde, il est seulement retranché
/// du budget du jour.
class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.name,
    required this.targetAmount,
    required this.priority,
    required this.isArchived,
    required this.savedAmount,
    required this.remainingAmount,
    required this.progressPct,
    required this.state,
    this.deadline,
    this.description,
    this.daysLeft,
    this.weeklyEffort,
    this.monthlyEffort,
    this.contributions = const [],
  });

  final String id;
  final String name;
  final String targetAmount;
  final DateTime? deadline;
  final GoalPriority priority;
  final bool isArchived;
  final String? description;
  final String savedAmount;
  final String remainingAmount;
  final double progressPct;
  final GoalState state;
  final int? daysLeft;

  /// Efforts INDICATIFS : null sans échéance, ou quand l'objectif est atteint ou en retard.
  final String? weeklyEffort;
  final String? monthlyEffort;

  /// Présent seulement dans le détail d'un objectif (pas dans la liste).
  final List<GoalContribution> contributions;

  bool get hasSavedMoney => _asDouble(savedAmount) > 0;

  factory SavingsGoal.fromJson(Map<String, dynamic> json) {
    final deadline = json['deadline'];
    return SavingsGoal(
      id: json['id'] as String,
      name: json['name'] as String,
      targetAmount: json['target_amount'].toString(),
      deadline: deadline == null ? null : DateTime.parse(deadline as String),
      priority: GoalPriority.fromApi(json['priority'] as String),
      isArchived: json['status'] == 'ARCHIVED',
      description: json['description'] as String?,
      savedAmount: json['saved_amount'].toString(),
      remainingAmount: json['remaining_amount'].toString(),
      progressPct: (json['progress_pct'] as num).toDouble(),
      state: GoalState.fromApi(json['state'] as String),
      daysLeft: json['days_left'] as int?,
      weeklyEffort: json['weekly_effort']?.toString(),
      monthlyEffort: json['monthly_effort']?.toString(),
      contributions: ((json['contributions'] as List<dynamic>?) ?? const [])
          .map((item) => GoalContribution.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}
