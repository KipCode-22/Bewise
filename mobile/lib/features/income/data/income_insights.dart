/// Revenus irréguliers et plan d'épargne (cahier §5.5, §5.6), calculés par le serveur. Montants en TEXTE.
library;

DateTime? _date(Object? value) => value == null ? null : DateTime.parse(value as String);

class IncomeMonth {
  const IncomeMonth({required this.dateFrom, required this.dateTo, required this.total, required this.entries});

  final DateTime dateFrom;
  final DateTime dateTo;
  final String total;
  final int entries;

  factory IncomeMonth.fromJson(Map<String, dynamic> json) => IncomeMonth(
        dateFrom: DateTime.parse(json['date_from'] as String),
        dateTo: DateTime.parse(json['date_to'] as String),
        total: json['total'].toString(),
        entries: json['entries'] as int,
      );
}

class EssentialItem {
  const EssentialItem({required this.kind, required this.label, required this.monthly, required this.covered, this.code});

  final String kind; // CHARGE | DEBT | SPENDING
  final String label;
  final String? code;
  final String monthly;
  final bool covered;

  factory EssentialItem.fromJson(Map<String, dynamic> json) => EssentialItem(
        kind: json['kind'] as String,
        label: json['label'] as String,
        code: json['code'] as String?,
        monthly: json['monthly'].toString(),
        covered: json['covered'] as bool,
      );
}

class SafetyReserve {
  const SafetyReserve({
    required this.target,
    required this.months,
    required this.current,
    required this.surplusLastMonth,
    required this.suggestedMonthly,
    this.goalId,
  });

  final String target;
  final int months;
  final String current;
  final String surplusLastMonth;
  final String suggestedMonthly;
  final String? goalId; // objectif « réserve » existant

  bool get hasSuggestion => (double.tryParse(suggestedMonthly) ?? 0) > 0;

  factory SafetyReserve.fromJson(Map<String, dynamic> json) => SafetyReserve(
        target: json['target'].toString(),
        months: json['months'] as int,
        current: json['current'].toString(),
        surplusLastMonth: json['surplus_last_month'].toString(),
        suggestedMonthly: json['suggested_monthly'].toString(),
        goalId: json['goal_id'] as String?,
      );
}

class GoalProposal {
  const GoalProposal({
    required this.goalId,
    required this.name,
    required this.proposedDeadline,
    required this.proposedMonthly,
    this.currentDeadline,
    this.currentMonthly,
  });

  final String goalId;
  final String name;
  final DateTime? currentDeadline;
  final String? currentMonthly;
  final DateTime proposedDeadline;
  final String proposedMonthly;

  factory GoalProposal.fromJson(Map<String, dynamic> json) => GoalProposal(
        goalId: json['goal_id'] as String,
        name: json['name'] as String,
        currentDeadline: _date(json['current_deadline']),
        currentMonthly: json['current_monthly']?.toString(),
        proposedDeadline: DateTime.parse(json['proposed_deadline'] as String),
        proposedMonthly: json['proposed_monthly'].toString(),
      );
}

class GoalPlan {
  const GoalPlan({required this.capacity, required this.required, required this.fits, required this.proposals});

  final String capacity;
  final String required;
  final bool fits;
  final List<GoalProposal> proposals;

  bool get hasGoals => (double.tryParse(required) ?? 0) > 0;

  factory GoalPlan.fromJson(Map<String, dynamic> json) => GoalPlan(
        capacity: json['capacity'].toString(),
        required: json['required'].toString(),
        fits: json['fits'] as bool,
        proposals: (json['proposals'] as List<dynamic>)
            .map((item) => GoalProposal.fromJson(item as Map<String, dynamic>))
            .toList(),
      );
}

class IncomeHypothesis {
  const IncomeHypothesis({required this.code, this.value, this.kind});

  final String code;
  final String? value;
  final String? kind;

  factory IncomeHypothesis.fromJson(Map<String, dynamic> json) =>
      IncomeHypothesis(code: json['code'] as String, value: json['value']?.toString(), kind: json['kind'] as String?);
}

class IncomeInsights {
  const IncomeInsights({
    required this.currency,
    required this.sufficientHistory,
    required this.referenceFromDeclared,
    required this.months,
    required this.lowIncomePeriod,
    required this.essentials,
    required this.essentialMonthly,
    required this.incomeSources,
    required this.hypotheses,
    this.situation,
    this.incomeFrequency,
    this.usualIncome,
    this.payday,
    this.average,
    this.reference,
    this.lowest,
    this.highest,
    this.regularity,
    this.entriesPerMonth,
    this.referenceDailyBudget,
    this.reserve,
    this.goalPlan,
  });

  final String currency;
  final String? situation;
  final String? incomeFrequency;
  final String? usualIncome;
  final int? payday;
  final List<String> incomeSources;
  final bool sufficientHistory;
  final bool referenceFromDeclared;
  final List<IncomeMonth> months;
  final String? average;
  final String? reference;
  final String? lowest;
  final String? highest;
  final String? regularity;
  final String? entriesPerMonth;
  final bool lowIncomePeriod;
  final List<EssentialItem> essentials;
  final String essentialMonthly;
  final String? referenceDailyBudget;
  final SafetyReserve? reserve;
  final GoalPlan? goalPlan;
  final List<IncomeHypothesis> hypotheses;

  factory IncomeInsights.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) =>
        ((json[key] as List<dynamic>?) ?? const []).map((item) => parse(item as Map<String, dynamic>)).toList();
    final reserve = json['reserve'];
    final plan = json['goal_plan'];
    return IncomeInsights(
      currency: json['currency'] as String,
      situation: json['situation'] as String?,
      incomeFrequency: json['income_frequency'] as String?,
      usualIncome: json['usual_income']?.toString(),
      payday: json['payday'] as int?,
      incomeSources: ((json['income_sources'] as List<dynamic>?) ?? const []).cast<String>(),
      sufficientHistory: json['sufficient_history'] as bool,
      referenceFromDeclared: json['reference_from_declared'] as bool? ?? false,
      months: list('months', IncomeMonth.fromJson),
      average: json['average']?.toString(),
      reference: json['reference']?.toString(),
      lowest: json['lowest']?.toString(),
      highest: json['highest']?.toString(),
      regularity: json['regularity'] as String?,
      entriesPerMonth: json['entries_per_month']?.toString(),
      lowIncomePeriod: json['low_income_period'] as bool? ?? false,
      essentials: list('essentials', EssentialItem.fromJson),
      essentialMonthly: json['essential_monthly'].toString(),
      referenceDailyBudget: json['reference_daily_budget']?.toString(),
      reserve: reserve == null ? null : SafetyReserve.fromJson(reserve as Map<String, dynamic>),
      goalPlan: plan == null ? null : GoalPlan.fromJson(plan as Map<String, dynamic>),
      hypotheses: list('hypotheses', IncomeHypothesis.fromJson),
    );
  }
}
