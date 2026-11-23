/// Dettes (je dois rembourser) et créances (on me doit de l'argent).
///
/// Tous les montants restent du TEXTE ("25000.00") : le reste à payer, le statut, le retard et l'état de chaque
/// échéance sont calculés par le serveur. L'application affiche, elle ne calcule jamais d'argent.
library;

enum DebtDirection {
  owed('OWED'), // une dette : je dois rembourser
  lent('LENT'); // une créance : j'ai prêté

  const DebtDirection(this.api);

  final String api;

  static DebtDirection fromApi(String value) =>
      DebtDirection.values.firstWhere((d) => d.api == value, orElse: () => DebtDirection.owed);
}

enum CounterpartyType {
  individual('INDIVIDUAL'),
  bank('BANK'),
  microfinance('MICROFINANCE'),
  other('OTHER');

  const CounterpartyType(this.api);

  final String api;

  static CounterpartyType fromApi(String value) =>
      CounterpartyType.values.firstWhere((c) => c.api == value, orElse: () => CounterpartyType.other);
}

enum RepaymentMode {
  lumpSum('LUMP_SUM'), // en une fois, à une date limite
  installments('INSTALLMENTS'), // selon un échéancier
  flexible('FLEXIBLE'); // quand on peut

  const RepaymentMode(this.api);

  final String api;

  static RepaymentMode fromApi(String value) =>
      RepaymentMode.values.firstWhere((m) => m.api == value, orElse: () => RepaymentMode.flexible);
}

enum DebtStatus {
  active('ACTIVE'),
  overdue('OVERDUE'),
  settled('SETTLED');

  const DebtStatus(this.api);

  final String api;

  static DebtStatus fromApi(String value) =>
      DebtStatus.values.firstWhere((s) => s.api == value, orElse: () => DebtStatus.active);
}

enum InstallmentState {
  paid('PAID'),
  partial('PARTIAL'),
  pending('PENDING'),
  late('LATE');

  const InstallmentState(this.api);

  final String api;

  static InstallmentState fromApi(String value) =>
      InstallmentState.values.firstWhere((s) => s.api == value, orElse: () => InstallmentState.pending);
}

DateTime? _date(Object? value) => value == null ? null : DateTime.parse(value as String);

/// Une échéance de l'échéancier, avec ce qui en a été couvert (imputation à la plus ancienne d'abord).
class DebtInstallment {
  const DebtInstallment({
    required this.seq,
    required this.dueDate,
    required this.amount,
    required this.paid,
    required this.remaining,
    required this.state,
  });

  final int seq;
  final DateTime dueDate;
  final String amount;
  final String paid;
  final String remaining;
  final InstallmentState state;

  factory DebtInstallment.fromJson(Map<String, dynamic> json) => DebtInstallment(
        seq: json['seq'] as int,
        dueDate: DateTime.parse(json['due_date'] as String),
        amount: json['amount'].toString(),
        paid: json['paid'].toString(),
        remaining: json['remaining'].toString(),
        state: InstallmentState.fromApi(json['state'] as String),
      );
}

/// Un remboursement (versé pour une dette, reçu pour une créance). Capital et intérêts sont séparés.
class DebtPayment {
  const DebtPayment({
    required this.id,
    required this.capital,
    required this.interest,
    required this.paidOn,
    this.note,
  });

  final String id;
  final String capital;
  final String interest;
  final DateTime paidOn;
  final String? note;

  bool get hasInterest => (double.tryParse(interest) ?? 0) > 0;

  factory DebtPayment.fromJson(Map<String, dynamic> json) => DebtPayment(
        id: json['id'] as String,
        capital: json['capital'].toString(),
        interest: json['interest'].toString(),
        paidOn: DateTime.parse(json['paid_on'] as String),
        note: json['note'] as String?,
      );
}

/// Charge récurrente « Remboursements » qui risque de compter deux fois la même mensualité.
class SimilarCharge {
  const SimilarCharge({required this.id, required this.name, required this.amount});

  final String id;
  final String name;
  final String amount;

  factory SimilarCharge.fromJson(Map<String, dynamic> json) => SimilarCharge(
        id: json['id'] as String,
        name: json['name'] as String,
        amount: json['amount'].toString(),
      );
}

class Debt {
  const Debt({
    required this.id,
    required this.direction,
    required this.counterparty,
    required this.counterpartyType,
    required this.principal,
    required this.borrowedOn,
    required this.repaymentMode,
    required this.repaidBeforeTracking,
    required this.status,
    required this.remainingCapital,
    required this.capitalPaid,
    required this.interestPaid,
    required this.progressPct,
    required this.overdueAmount,
    required this.countedInBalance,
    this.dueDate,
    this.interestRatePct,
    this.note,
    this.expectedInterest,
    this.daysOverdue,
    this.nextDueDate,
    this.nextDueAmount,
    this.schedule = const [],
    this.payments = const [],
    this.similarCharges = const [],
  });

  final String id;
  final DebtDirection direction;
  final String counterparty;
  final CounterpartyType counterpartyType;
  final String principal;
  final DateTime borrowedOn;
  final DateTime? dueDate;

  /// Taux annuel simple, en % ("12.500"). Null : sans intérêt ou inconnu.
  final String? interestRatePct;
  final RepaymentMode repaymentMode;

  /// Capital remboursé avant de commencer le suivi (emprunt déjà en cours). Ne touche jamais le solde.
  final String repaidBeforeTracking;
  final String? note;

  // --- Calculé par le serveur ---
  final DebtStatus status;
  final String remainingCapital;
  final String capitalPaid;
  final String interestPaid;
  final String? expectedInterest;
  final double progressPct;
  final String overdueAmount;
  final int? daysOverdue;
  final DateTime? nextDueDate;
  final String? nextDueAmount;

  /// Faux pour un emprunt antérieur au solde de départ : il y était déjà inclus.
  final bool countedInBalance;

  /// Présents seulement dans le détail.
  final List<DebtInstallment> schedule;
  final List<DebtPayment> payments;
  final List<SimilarCharge> similarCharges;

  bool get isLent => direction == DebtDirection.lent;
  bool get isSettled => status == DebtStatus.settled;
  bool get hasRate => (double.tryParse(interestRatePct ?? '') ?? 0) > 0;
  bool get wasOngoing => (double.tryParse(repaidBeforeTracking) ?? 0) > 0;

  factory Debt.fromJson(Map<String, dynamic> json) => Debt(
        id: json['id'] as String,
        direction: DebtDirection.fromApi(json['direction'] as String),
        counterparty: json['counterparty'] as String,
        counterpartyType: CounterpartyType.fromApi(json['counterparty_type'] as String),
        principal: json['principal'].toString(),
        borrowedOn: DateTime.parse(json['borrowed_on'] as String),
        dueDate: _date(json['due_date']),
        interestRatePct: json['interest_rate_pct']?.toString(),
        repaymentMode: RepaymentMode.fromApi(json['repayment_mode'] as String),
        repaidBeforeTracking: json['repaid_before_tracking']?.toString() ?? '0',
        note: json['note'] as String?,
        status: DebtStatus.fromApi(json['status'] as String),
        remainingCapital: json['remaining_capital'].toString(),
        capitalPaid: json['capital_paid'].toString(),
        interestPaid: json['interest_paid'].toString(),
        expectedInterest: json['expected_interest']?.toString(),
        progressPct: (json['progress_pct'] as num).toDouble(),
        overdueAmount: json['overdue_amount'].toString(),
        daysOverdue: json['days_overdue'] as int?,
        nextDueDate: _date(json['next_due_date']),
        nextDueAmount: json['next_due_amount']?.toString(),
        countedInBalance: json['counted_in_balance'] as bool? ?? true,
        schedule: ((json['schedule'] as List<dynamic>?) ?? const [])
            .map((item) => DebtInstallment.fromJson(item as Map<String, dynamic>))
            .toList(),
        payments: ((json['payments'] as List<dynamic>?) ?? const [])
            .map((item) => DebtPayment.fromJson(item as Map<String, dynamic>))
            .toList(),
        similarCharges: ((json['similar_charges'] as List<dynamic>?) ?? const [])
            .map((item) => SimilarCharge.fromJson(item as Map<String, dynamic>))
            .toList(),
      );
}

/// Un côté de la synthèse : à rembourser, ou à recevoir.
class DebtSideSummary {
  const DebtSideSummary({
    required this.count,
    required this.remaining,
    required this.overdueCount,
    required this.overdueAmount,
    required this.interestMonth,
    this.nextDueDate,
    this.nextDueAmount,
  });

  static const empty = DebtSideSummary(
    count: 0,
    remaining: '0',
    overdueCount: 0,
    overdueAmount: '0',
    interestMonth: '0',
  );

  final int count;
  final String remaining;
  final int overdueCount;
  final String overdueAmount;
  final String interestMonth;
  final DateTime? nextDueDate;
  final String? nextDueAmount;

  factory DebtSideSummary.fromJson(Map<String, dynamic> json) => DebtSideSummary(
        count: json['count'] as int,
        remaining: json['remaining'].toString(),
        overdueCount: json['overdue_count'] as int,
        overdueAmount: json['overdue_amount'].toString(),
        interestMonth: json['interest_month'].toString(),
        nextDueDate: _date(json['next_due_date']),
        nextDueAmount: json['next_due_amount']?.toString(),
      );
}

class DebtsSummary {
  const DebtsSummary({required this.owed, required this.lent});

  static const empty = DebtsSummary(owed: DebtSideSummary.empty, lent: DebtSideSummary.empty);

  final DebtSideSummary owed;

  /// À recevoir : JAMAIS compté comme de l'argent disponible.
  final DebtSideSummary lent;

  bool get isEmpty => owed.count == 0 && lent.count == 0;

  factory DebtsSummary.fromJson(Map<String, dynamic> json) => DebtsSummary(
        owed: DebtSideSummary.fromJson(json['owed'] as Map<String, dynamic>),
        lent: DebtSideSummary.fromJson(json['lent'] as Map<String, dynamic>),
      );
}

enum StrategyKind {
  avalanche('AVALANCHE'), // taux le plus élevé d'abord
  snowball('SNOWBALL'); // plus petite dette d'abord

  const StrategyKind(this.api);

  final String api;

  static StrategyKind? fromApi(String? value) {
    for (final kind in StrategyKind.values) {
      if (kind.api == value) return kind;
    }
    return null;
  }
}

class StrategyStep {
  const StrategyStep({
    required this.debtId,
    required this.counterparty,
    required this.remaining,
    required this.interestRatePct,
    this.paidOffMonth,
  });

  final String debtId;
  final String counterparty;
  final String remaining;
  final String interestRatePct;
  final int? paidOffMonth;

  factory StrategyStep.fromJson(Map<String, dynamic> json) => StrategyStep(
        debtId: json['debt_id'] as String,
        counterparty: json['counterparty'] as String,
        remaining: json['remaining'].toString(),
        interestRatePct: json['interest_rate_pct'].toString(),
        paidOffMonth: json['paid_off_month'] as int?,
      );
}

class StrategyResult {
  const StrategyResult({
    required this.kind,
    required this.order,
    required this.feasible,
    this.months,
    this.totalInterest,
  });

  final StrategyKind kind;
  final List<StrategyStep> order;
  final bool feasible;
  final int? months;
  final String? totalInterest;

  factory StrategyResult.fromJson(Map<String, dynamic> json) => StrategyResult(
        kind: StrategyKind.fromApi(json['strategy'] as String?) ?? StrategyKind.avalanche,
        order: (json['order'] as List<dynamic>)
            .map((item) => StrategyStep.fromJson(item as Map<String, dynamic>))
            .toList(),
        feasible: json['feasible'] as bool,
        months: json['months'] as int?,
        totalInterest: json['total_interest']?.toString(),
      );
}

class StrategyComparison {
  const StrategyComparison({
    required this.minimumMonthly,
    required this.avalanche,
    required this.snowball,
    this.monthlyBudget,
    this.cheapest,
    this.interestSaved,
  });

  final String? monthlyBudget;
  final String minimumMonthly;
  final StrategyResult avalanche;
  final StrategyResult snowball;
  final StrategyKind? cheapest;
  final String? interestSaved;

  bool get hasDebts => avalanche.order.isNotEmpty;

  factory StrategyComparison.fromJson(Map<String, dynamic> json) => StrategyComparison(
        monthlyBudget: json['monthly_budget']?.toString(),
        minimumMonthly: json['minimum_monthly'].toString(),
        avalanche: StrategyResult.fromJson(json['avalanche'] as Map<String, dynamic>),
        snowball: StrategyResult.fromJson(json['snowball'] as Map<String, dynamic>),
        cheapest: StrategyKind.fromApi(json['cheapest'] as String?),
        interestSaved: json['interest_saved']?.toString(),
      );
}
