/// Réponses du simulateur (cahier §5.2). Tout est calculé par le serveur ; les montants restent du TEXTE.
/// Le serveur n'envoie aucune phrase : des codes et des valeurs, que l'application rédige en français ou en anglais.
library;

import '../../transactions/data/transaction.dart';

DateTime? _date(Object? value) => value == null ? null : DateTime.parse(value as String);

/// Un chiffre qui explique une appréciation, ou une hypothèse du calcul.
class SimFactor {
  const SimFactor({required this.code, this.value, this.kind});

  final String code;
  final String? value;
  final String? kind; // money | number | date | percent

  factory SimFactor.fromJson(Map<String, dynamic> json) =>
      SimFactor(code: json['code'] as String, value: json['value']?.toString(), kind: json['kind'] as String?);
}

enum Assessment {
  comfortable('COMFORTABLE'),
  tight('TIGHT'),
  difficult('DIFFICULT'),
  toPlan('TO_PLAN'),
  impossible('IMPOSSIBLE');

  const Assessment(this.api);

  final String api;

  static Assessment fromApi(String value) =>
      Assessment.values.firstWhere((a) => a.api == value, orElse: () => Assessment.tight);
}

class SimBaseline {
  const SimBaseline({
    required this.balance,
    required this.chargesDue,
    required this.debtsDue,
    required this.reserved,
    required this.available,
    required this.perDay,
    required this.daysLeft,
    required this.projectedBalance,
  });

  final String balance;
  final String chargesDue;
  final String debtsDue;
  final String reserved;
  final String available;
  final String perDay;
  final int daysLeft;
  final String projectedBalance;

  factory SimBaseline.fromJson(Map<String, dynamic> json) => SimBaseline(
        balance: json['balance'].toString(),
        chargesDue: json['charges_due'].toString(),
        debtsDue: json['debts_due'].toString(),
        reserved: json['reserved'].toString(),
        available: json['available'].toString(),
        perDay: json['per_day'].toString(),
        daysLeft: json['days_left'] as int,
        projectedBalance: json['projected_balance'].toString(),
      );
}

class GoalImpact {
  const GoalImpact({
    required this.goalId,
    required this.name,
    required this.effortBeforeHorizon,
    required this.fitsBefore,
    required this.fitsAfter,
  });

  final String goalId;
  final String name;
  final String effortBeforeHorizon;
  final bool fitsBefore;
  final bool fitsAfter;

  /// Le plan de l'objectif tenait avant l'achat, et plus après.
  bool get broken => fitsBefore && !fitsAfter;

  factory GoalImpact.fromJson(Map<String, dynamic> json) => GoalImpact(
        goalId: json['goal_id'] as String,
        name: json['name'] as String,
        effortBeforeHorizon: json['effort_before_horizon'].toString(),
        fitsBefore: json['fits_before'] as bool,
        fitsAfter: json['fits_after'] as bool,
      );
}

class Scenario {
  const Scenario({
    required this.deferred,
    required this.purchaseDate,
    required this.paidBeforeHorizon,
    required this.paidAfterHorizon,
    required this.availableAfter,
    required this.perDayAfter,
    required this.projectedBalance,
    required this.assessment,
    required this.factors,
    required this.goals,
    this.preparePerDay,
    this.perDayIfPreparing,
    this.firstPaymentAfter,
  });

  final bool deferred;
  final DateTime purchaseDate;
  final String paidBeforeHorizon;
  final String paidAfterHorizon;
  final String availableAfter;
  final String perDayAfter;
  final String projectedBalance;
  final Assessment assessment;
  final List<SimFactor> factors;
  final List<GoalImpact> goals;

  /// Paiement qui tombe après le prochain revenu : à mettre de côté chaque jour pour être prêt.
  final String? preparePerDay;
  final String? perDayIfPreparing;
  final DateTime? firstPaymentAfter;

  bool get hasLaterPayment => (double.tryParse(paidAfterHorizon) ?? 0) > 0;
  List<GoalImpact> get brokenGoals => goals.where((g) => g.broken).toList();

  factory Scenario.fromJson(Map<String, dynamic> json) => Scenario(
        deferred: json['timing'] == 'DEFERRED',
        purchaseDate: DateTime.parse(json['purchase_date'] as String),
        paidBeforeHorizon: json['paid_before_horizon'].toString(),
        paidAfterHorizon: json['paid_after_horizon'].toString(),
        availableAfter: json['available_after'].toString(),
        perDayAfter: json['per_day_after'].toString(),
        projectedBalance: json['projected_balance'].toString(),
        assessment: Assessment.fromApi(json['assessment'] as String),
        factors: ((json['factors'] as List<dynamic>?) ?? const [])
            .map((item) => SimFactor.fromJson(item as Map<String, dynamic>))
            .toList(),
        goals: ((json['goals'] as List<dynamic>?) ?? const [])
            .map((item) => GoalImpact.fromJson(item as Map<String, dynamic>))
            .toList(),
        preparePerDay: json['prepare_per_day']?.toString(),
        perDayIfPreparing: json['per_day_if_preparing']?.toString(),
        firstPaymentAfter: _date(json['first_payment_after']),
      );
}

enum PayKind {
  cash('CASH'),
  installments('INSTALLMENTS'),
  goal('GOAL');

  const PayKind(this.api);

  final String api;

  static PayKind fromApi(String value) => PayKind.values.firstWhere((k) => k.api == value, orElse: () => PayKind.cash);
}

class OptionResult {
  const OptionResult({
    required this.kind,
    required this.count,
    required this.frequency,
    required this.totalCost,
    required this.interest,
    required this.goalUsed,
    required this.immediate,
    required this.deferred,
    this.interestRatePct,
    this.installmentAmount,
    this.goalId,
    this.goalName,
    this.goalProgressAfter,
  });

  final PayKind kind;
  final int count;
  final String frequency;
  final String? interestRatePct;
  final String totalCost;
  final String interest;
  final String? installmentAmount;
  final String? goalId;
  final String? goalName;
  final String goalUsed;
  final double? goalProgressAfter;
  final Scenario immediate;
  final Scenario deferred;

  bool get hasInterest => (double.tryParse(interest) ?? 0) > 0;

  factory OptionResult.fromJson(Map<String, dynamic> json) => OptionResult(
        kind: PayKind.fromApi(json['kind'] as String),
        count: json['count'] as int,
        frequency: json['frequency'] as String,
        interestRatePct: json['interest_rate_pct']?.toString(),
        totalCost: json['total_cost'].toString(),
        interest: json['interest'].toString(),
        installmentAmount: json['installment_amount']?.toString(),
        goalId: json['goal_id'] as String?,
        goalName: json['goal_name'] as String?,
        goalUsed: json['goal_used'].toString(),
        goalProgressAfter: (json['goal_progress_after'] as num?)?.toDouble(),
        immediate: Scenario.fromJson(json['immediate'] as Map<String, dynamic>),
        deferred: Scenario.fromJson(json['deferred'] as Map<String, dynamic>),
      );
}

class SimSuggestion {
  const SimSuggestion({
    required this.code,
    this.date,
    this.count,
    this.amount,
    this.goalId,
    this.goalName,
    this.weekly,
    this.monthly,
  });

  final String code; // DEFER | SPREAD | USE_GOAL | CREATE_GOAL
  final DateTime? date;
  final int? count;
  final String? amount;
  final String? goalId;
  final String? goalName;
  final String? weekly;
  final String? monthly;

  factory SimSuggestion.fromJson(Map<String, dynamic> json) => SimSuggestion(
        code: json['code'] as String,
        date: _date(json['date']),
        count: json['count'] as int?,
        amount: json['amount']?.toString(),
        goalId: json['goal_id'] as String?,
        goalName: json['goal_name'] as String?,
        weekly: json['weekly']?.toString(),
        monthly: json['monthly']?.toString(),
      );
}

class PurchaseSimulation {
  const PurchaseSimulation({
    required this.currency,
    required this.horizon,
    required this.horizonIsNextIncome,
    required this.name,
    required this.amount,
    required this.essential,
    required this.deferredDate,
    required this.baseline,
    required this.averageDailyExpense,
    required this.options,
    required this.suggestions,
    required this.hypotheses,
    this.category,
  });

  final String currency;
  final DateTime horizon;
  final bool horizonIsNextIncome;
  final String name;
  final String amount;
  final bool essential;
  final CategoryRef? category;
  final DateTime deferredDate;
  final SimBaseline baseline;
  final String averageDailyExpense;
  final List<OptionResult> options;
  final List<SimSuggestion> suggestions;
  final List<SimFactor> hypotheses;

  factory PurchaseSimulation.fromJson(Map<String, dynamic> json) {
    final category = json['category'] as Map<String, dynamic>?;
    return PurchaseSimulation(
      currency: json['currency'] as String,
      horizon: DateTime.parse(json['horizon'] as String),
      horizonIsNextIncome: json['horizon_is_next_income'] as bool,
      name: json['name'] as String,
      amount: json['amount'].toString(),
      essential: json['essential'] as bool,
      category: category == null ? null : CategoryRef.fromJson(category),
      deferredDate: DateTime.parse(json['deferred_date'] as String),
      baseline: SimBaseline.fromJson(json['baseline'] as Map<String, dynamic>),
      averageDailyExpense: json['average_daily_expense'].toString(),
      options: (json['options'] as List<dynamic>)
          .map((item) => OptionResult.fromJson(item as Map<String, dynamic>))
          .toList(),
      suggestions: (json['suggestions'] as List<dynamic>)
          .map((item) => SimSuggestion.fromJson(item as Map<String, dynamic>))
          .toList(),
      hypotheses: (json['hypotheses'] as List<dynamic>)
          .map((item) => SimFactor.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class GoalMonths {
  const GoalMonths({required this.goalId, required this.name, required this.remaining, required this.months});

  final String goalId;
  final String name;
  final String remaining;
  final int months;

  factory GoalMonths.fromJson(Map<String, dynamic> json) => GoalMonths(
        goalId: json['goal_id'] as String,
        name: json['name'] as String,
        remaining: json['remaining'].toString(),
        months: json['months'] as int,
      );
}

/// Scénario d'économie : « et si je réduisais de X % mes dépenses de cette catégorie ? »
class SavingsScenario {
  const SavingsScenario({
    required this.currency,
    required this.category,
    required this.essential,
    required this.reductionPct,
    required this.sufficientHistory,
    required this.historyDays,
    required this.windowDays,
    required this.categorySpent,
    required this.monthlyAverage,
    required this.monthlySaving,
    required this.goals,
    required this.hypotheses,
    this.purchaseAmount,
    this.purchaseMonths,
  });

  final String currency;
  final CategoryRef category;
  final bool essential;
  final int reductionPct;
  final bool sufficientHistory;
  final int historyDays;
  final int windowDays;
  final String categorySpent;
  final String monthlyAverage;
  final String monthlySaving;
  final List<GoalMonths> goals;
  final String? purchaseAmount;
  final int? purchaseMonths;
  final List<SimFactor> hypotheses;

  factory SavingsScenario.fromJson(Map<String, dynamic> json) {
    final category = json['category'] as Map<String, dynamic>;
    return SavingsScenario(
      currency: json['currency'] as String,
      category: CategoryRef.fromJson(category),
      essential: json['essential'] as bool,
      reductionPct: json['reduction_pct'] as int,
      sufficientHistory: json['sufficient_history'] as bool,
      historyDays: json['history_days'] as int,
      windowDays: json['window_days'] as int,
      categorySpent: json['category_spent'].toString(),
      monthlyAverage: json['monthly_average'].toString(),
      monthlySaving: json['monthly_saving'].toString(),
      goals: (json['goals'] as List<dynamic>)
          .map((item) => GoalMonths.fromJson(item as Map<String, dynamic>))
          .toList(),
      purchaseAmount: json['purchase_amount']?.toString(),
      purchaseMonths: json['purchase_months'] as int?,
      hypotheses: (json['hypotheses'] as List<dynamic>)
          .map((item) => SimFactor.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}
