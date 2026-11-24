/// Prévisions indicatives calculées par le serveur (cahier §5.4). Les montants restent du TEXTE ; l'application ne
/// fait que les afficher, et les convertit en nombres seulement pour placer les points du graphique.
library;

DateTime? _date(Object? value) => value == null ? null : DateTime.parse(value as String);

/// Une estimation n'est jamais un chiffre unique : basse, centrale, haute.
class ForecastRange {
  const ForecastRange({required this.low, required this.mid, required this.high});

  final String low;
  final String mid;
  final String high;

  factory ForecastRange.fromJson(Map<String, dynamic> json) =>
      ForecastRange(low: json['low'].toString(), mid: json['mid'].toString(), high: json['high'].toString());
}

class PeriodForecast {
  const PeriodForecast({
    required this.dateFrom,
    required this.dateTo,
    required this.alreadySpent,
    required this.variable,
    required this.scheduled,
    required this.total,
  });

  final DateTime dateFrom;
  final DateTime dateTo;
  final String alreadySpent;
  final ForecastRange variable;
  final String scheduled;
  final ForecastRange total;

  factory PeriodForecast.fromJson(Map<String, dynamic> json) => PeriodForecast(
        dateFrom: DateTime.parse(json['date_from'] as String),
        dateTo: DateTime.parse(json['date_to'] as String),
        alreadySpent: json['already_spent'].toString(),
        variable: ForecastRange.fromJson(json['variable'] as Map<String, dynamic>),
        scheduled: json['scheduled'].toString(),
        total: ForecastRange.fromJson(json['total'] as Map<String, dynamic>),
      );
}

class CurvePoint {
  const CurvePoint({required this.date, required this.low, required this.mid, required this.high, required this.withExpected});

  final DateTime date;
  final String low;
  final String mid;
  final String high;
  final String withExpected;

  factory CurvePoint.fromJson(Map<String, dynamic> json) => CurvePoint(
        date: DateTime.parse(json['date'] as String),
        low: json['low'].toString(),
        mid: json['mid'].toString(),
        high: json['high'].toString(),
        withExpected: json['with_expected'].toString(),
      );
}

enum BalanceRisk {
  none('NONE'),
  possible('POSSIBLE'), // seulement dans la fourchette basse
  likely('LIKELY'); // dans l'estimation centrale

  const BalanceRisk(this.api);

  final String api;

  static BalanceRisk fromApi(String value) =>
      BalanceRisk.values.firstWhere((r) => r.api == value, orElse: () => BalanceRisk.none);
}

class BalanceForecast {
  const BalanceForecast({
    required this.start,
    required this.points,
    required this.lowestDate,
    required this.lowest,
    required this.risk,
    this.riskDate,
  });

  final String start;
  final List<CurvePoint> points;
  final DateTime lowestDate;
  final String lowest;
  final BalanceRisk risk;
  final DateTime? riskDate;

  /// Des entrées attendues (revenus, remboursements qu'on vous doit) changent-elles la courbe ?
  bool get hasExpected => points.any((p) => p.withExpected != p.mid);

  factory BalanceForecast.fromJson(Map<String, dynamic> json) => BalanceForecast(
        start: json['start'].toString(),
        points: (json['points'] as List<dynamic>)
            .map((item) => CurvePoint.fromJson(item as Map<String, dynamic>))
            .toList(),
        lowestDate: DateTime.parse(json['lowest_date'] as String),
        lowest: json['lowest'].toString(),
        risk: BalanceRisk.fromApi(json['risk'] as String),
        riskDate: _date(json['risk_date']),
      );
}

class CategoryTrend {
  const CategoryTrend({
    required this.code,
    required this.name,
    required this.recentMonthly,
    required this.previousMonthly,
    this.changePct,
  });

  final String? code;
  final String? name;
  final String recentMonthly;
  final String previousMonthly;
  final double? changePct; // null : catégorie nouvelle

  factory CategoryTrend.fromJson(Map<String, dynamic> json) => CategoryTrend(
        code: json['code'] as String?,
        name: json['name'] as String?,
        recentMonthly: json['recent_monthly'].toString(),
        previousMonthly: json['previous_monthly'].toString(),
        changePct: (json['change_pct'] as num?)?.toDouble(),
      );
}

class SavingsCapacity {
  const SavingsCapacity({
    required this.income,
    required this.expense,
    required this.debtPaid,
    required this.monthly,
    required this.goalsMonthlyEffort,
    this.coversGoals,
  });

  final String income;
  final String expense;
  final String debtPaid;
  final ForecastRange monthly;
  final String goalsMonthlyEffort;
  final bool? coversGoals;

  bool get isNegative => (double.tryParse(monthly.mid) ?? 0) < 0;

  factory SavingsCapacity.fromJson(Map<String, dynamic> json) => SavingsCapacity(
        income: json['income'].toString(),
        expense: json['expense'].toString(),
        debtPaid: json['debt_paid'].toString(),
        monthly: ForecastRange.fromJson(json['monthly'] as Map<String, dynamic>),
        goalsMonthlyEffort: json['goals_monthly_effort'].toString(),
        coversGoals: json['covers_goals'] as bool?,
      );
}

class ForecastHypothesis {
  const ForecastHypothesis({required this.code, this.value, this.kind});

  final String code;
  final String? value;
  final String? kind;

  factory ForecastHypothesis.fromJson(Map<String, dynamic> json) =>
      ForecastHypothesis(code: json['code'] as String, value: json['value']?.toString(), kind: json['kind'] as String?);
}

class Forecast {
  const Forecast({
    required this.currency,
    required this.sufficientHistory,
    required this.historyDays,
    required this.windowDays,
    required this.risingCategories,
    required this.hypotheses,
    this.uncertainty,
    this.variabilityPct,
    this.dailyAverage,
    this.week,
    this.month,
    this.balance,
    this.savingsCapacity,
  });

  final String currency;
  final bool sufficientHistory;
  final int historyDays;
  final int windowDays;
  final String? uncertainty; // LOW | MEDIUM | HIGH
  final double? variabilityPct;
  final String? dailyAverage;
  final PeriodForecast? week;
  final PeriodForecast? month;
  final BalanceForecast? balance;
  final List<CategoryTrend> risingCategories;
  final SavingsCapacity? savingsCapacity;
  final List<ForecastHypothesis> hypotheses;

  factory Forecast.fromJson(Map<String, dynamic> json) {
    T? sub<T>(String key, T Function(Map<String, dynamic>) parse) {
      final value = json[key];
      return value == null ? null : parse(value as Map<String, dynamic>);
    }

    return Forecast(
      currency: json['currency'] as String,
      sufficientHistory: json['sufficient_history'] as bool,
      historyDays: json['history_days'] as int,
      windowDays: json['window_days'] as int,
      uncertainty: json['uncertainty'] as String?,
      variabilityPct: (json['variability_pct'] as num?)?.toDouble(),
      dailyAverage: json['daily_average']?.toString(),
      week: sub('week', PeriodForecast.fromJson),
      month: sub('month', PeriodForecast.fromJson),
      balance: sub('balance', BalanceForecast.fromJson),
      risingCategories: ((json['rising_categories'] as List<dynamic>?) ?? const [])
          .map((item) => CategoryTrend.fromJson(item as Map<String, dynamic>))
          .toList(),
      savingsCapacity: sub('savings_capacity', SavingsCapacity.fromJson),
      hypotheses: ((json['hypotheses'] as List<dynamic>?) ?? const [])
          .map((item) => ForecastHypothesis.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}
