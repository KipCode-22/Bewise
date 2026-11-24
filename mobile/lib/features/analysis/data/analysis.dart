/// Analyse des habitudes (cahier §5.3, §4.2), calculée par le serveur. Montants en TEXTE.
library;

import '../../transactions/data/transaction.dart';

/// Catégorie telle que la renvoie l'analyse (identifiant, code stable, nom).
class AnalysisCategory {
  const AnalysisCategory({this.id, this.code, this.name});

  final String? id;
  final String? code;
  final String? name;

  /// Pour pré-remplir un formulaire (charge récurrente) : seulement si la catégorie est connue.
  CategoryRef? get ref =>
      id == null ? null : CategoryRef(id: id!, code: code, name: name ?? '', isCommon: code != null);

  factory AnalysisCategory.fromJson(Map<String, dynamic> json) => AnalysisCategory(
        id: json['category_id'] as String?,
        code: json['code'] as String?,
        name: json['name'] as String?,
      );
}

class CategorySpend {
  const CategorySpend({
    required this.category,
    required this.amount,
    required this.sharePct,
    required this.monthly,
    required this.essential,
  });

  final AnalysisCategory category;
  final String amount;
  final double sharePct;
  final String monthly;
  final bool essential;

  factory CategorySpend.fromJson(Map<String, dynamic> json) => CategorySpend(
        category: AnalysisCategory.fromJson(json),
        amount: json['amount'].toString(),
        sharePct: (json['share_pct'] as num).toDouble(),
        monthly: json['monthly'].toString(),
        essential: json['essential'] as bool,
      );
}

class SpendingAverages {
  const SpendingAverages({required this.daily, required this.weekly, required this.monthly});

  final String daily;
  final String weekly;
  final String monthly;

  factory SpendingAverages.fromJson(Map<String, dynamic> json) => SpendingAverages(
        daily: json['daily'].toString(),
        weekly: json['weekly'].toString(),
        monthly: json['monthly'].toString(),
      );
}

class MonthBlock {
  const MonthBlock({required this.dateFrom, required this.dateTo, required this.income, required this.expense});

  final DateTime dateFrom;
  final DateTime dateTo;
  final String income;
  final String expense;

  factory MonthBlock.fromJson(Map<String, dynamic> json) => MonthBlock(
        dateFrom: DateTime.parse(json['date_from'] as String),
        dateTo: DateTime.parse(json['date_to'] as String),
        income: json['income'].toString(),
        expense: json['expense'].toString(),
      );
}

class RecurringPattern {
  const RecurringPattern({
    required this.label,
    required this.category,
    required this.typicalAmount,
    required this.frequency,
    required this.count,
    required this.monthlyCost,
    required this.lastDate,
  });

  final String label;
  final AnalysisCategory category;
  final String typicalAmount;
  final String frequency; // WEEKLY | MONTHLY
  final int count;
  final String monthlyCost;
  final DateTime lastDate;

  factory RecurringPattern.fromJson(Map<String, dynamic> json) => RecurringPattern(
        label: json['label'] as String,
        category: AnalysisCategory.fromJson(json),
        typicalAmount: json['typical_amount'].toString(),
        frequency: json['frequency'] as String,
        count: json['count'] as int,
        monthlyCost: json['monthly_cost'].toString(),
        lastDate: DateTime.parse(json['last_date'] as String),
      );
}

class SmallPurchases {
  const SmallPurchases({
    required this.category,
    required this.threshold,
    required this.perMonth,
    required this.monthlyTotal,
    required this.typicalAmount,
  });

  final AnalysisCategory category;
  final String threshold;
  final String perMonth;
  final String monthlyTotal;
  final String typicalAmount;

  factory SmallPurchases.fromJson(Map<String, dynamic> json) => SmallPurchases(
        category: AnalysisCategory.fromJson(json),
        threshold: json['threshold'].toString(),
        perMonth: json['per_month'].toString(),
        monthlyTotal: json['monthly_total'].toString(),
        typicalAmount: json['typical_amount'].toString(),
      );
}

class UnusualExpense {
  const UnusualExpense({
    required this.day,
    required this.amount,
    required this.category,
    required this.usualAmount,
    required this.times,
    this.description,
  });

  final DateTime day;
  final String amount;
  final AnalysisCategory category;
  final String? description;
  final String usualAmount;
  final double times;

  factory UnusualExpense.fromJson(Map<String, dynamic> json) => UnusualExpense(
        day: DateTime.parse(json['day'] as String),
        amount: json['amount'].toString(),
        category: AnalysisCategory.fromJson(json),
        description: json['description'] as String?,
        usualAmount: json['usual_amount'].toString(),
        times: (json['times'] as num).toDouble(),
      );
}

class Trend {
  const Trend({required this.category, required this.recentMonthly, required this.previousMonthly, this.changePct});

  final AnalysisCategory category;
  final String recentMonthly;
  final String previousMonthly;
  final double? changePct;

  factory Trend.fromJson(Map<String, dynamic> json) => Trend(
        category: AnalysisCategory.fromJson(json),
        recentMonthly: json['recent_monthly'].toString(),
        previousMonthly: json['previous_monthly'].toString(),
        changePct: (json['change_pct'] as num?)?.toDouble(),
      );
}

class SavingOpportunity {
  const SavingOpportunity({
    required this.category,
    required this.monthly,
    required this.reductionPct,
    required this.estimatedSaving,
  });

  final AnalysisCategory category;
  final String monthly;
  final int reductionPct;
  final String estimatedSaving;

  factory SavingOpportunity.fromJson(Map<String, dynamic> json) => SavingOpportunity(
        category: AnalysisCategory.fromJson(json),
        monthly: json['monthly'].toString(),
        reductionPct: json['reduction_pct'] as int,
        estimatedSaving: json['estimated_saving'].toString(),
      );
}

class AnalysisHypothesis {
  const AnalysisHypothesis({required this.code, this.value, this.kind});

  final String code;
  final String? value;
  final String? kind;

  factory AnalysisHypothesis.fromJson(Map<String, dynamic> json) =>
      AnalysisHypothesis(code: json['code'] as String, value: json['value']?.toString(), kind: json['kind'] as String?);
}

class Analysis {
  const Analysis({
    required this.currency,
    required this.sufficientHistory,
    required this.historyDays,
    required this.windowDays,
    required this.topCategories,
    required this.evolution,
    required this.risingCategories,
    required this.recurringPatterns,
    required this.smallPurchases,
    required this.unusualExpenses,
    required this.savingOpportunities,
    required this.hypotheses,
    this.totalSpent,
    this.averages,
    this.expenseChangePct,
  });

  final String currency;
  final bool sufficientHistory;
  final int historyDays;
  final int windowDays;
  final String? totalSpent;
  final SpendingAverages? averages;
  final List<CategorySpend> topCategories;
  final List<MonthBlock> evolution;
  final double? expenseChangePct;
  final List<Trend> risingCategories;
  final List<RecurringPattern> recurringPatterns;
  final List<SmallPurchases> smallPurchases;
  final List<UnusualExpense> unusualExpenses;
  final List<SavingOpportunity> savingOpportunities;
  final List<AnalysisHypothesis> hypotheses;

  factory Analysis.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) =>
        ((json[key] as List<dynamic>?) ?? const []).map((item) => parse(item as Map<String, dynamic>)).toList();
    final averages = json['averages'];
    return Analysis(
      currency: json['currency'] as String,
      sufficientHistory: json['sufficient_history'] as bool,
      historyDays: json['history_days'] as int,
      windowDays: json['window_days'] as int,
      totalSpent: json['total_spent']?.toString(),
      averages: averages == null ? null : SpendingAverages.fromJson(averages as Map<String, dynamic>),
      topCategories: list('top_categories', CategorySpend.fromJson),
      evolution: list('evolution', MonthBlock.fromJson),
      expenseChangePct: (json['expense_change_pct'] as num?)?.toDouble(),
      risingCategories: list('rising_categories', Trend.fromJson),
      recurringPatterns: list('recurring_patterns', RecurringPattern.fromJson),
      smallPurchases: list('small_purchases', SmallPurchases.fromJson),
      unusualExpenses: list('unusual_expenses', UnusualExpense.fromJson),
      savingOpportunities: list('saving_opportunities', SavingOpportunity.fromJson),
      hypotheses: list('hypotheses', AnalysisHypothesis.fromJson),
    );
  }
}
