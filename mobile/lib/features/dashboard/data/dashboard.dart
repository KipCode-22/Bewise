import '../../debts/data/debt.dart';
import '../../transactions/data/transaction.dart';

/// Les montants restent du TEXTE (comme dans l'API). Ils ne sont convertis en nombre que pour
/// dessiner des barres : jamais pour calculer un solde, c'est le serveur qui calcule.
double asDouble(String? amount) => double.tryParse(amount ?? '') ?? 0;

class MonthTotals {
  const MonthTotals({
    required this.incomeConfirmed,
    required this.incomeExpected,
    required this.expense,
    required this.net,
    required this.count,
  });

  final String incomeConfirmed;
  final String incomeExpected;
  final String expense;
  final String net;
  final int count;

  bool get hasExpectedIncome => asDouble(incomeExpected) > 0;

  factory MonthTotals.fromJson(Map<String, dynamic> json) => MonthTotals(
        incomeConfirmed: json['income_confirmed'].toString(),
        incomeExpected: json['income_expected'].toString(),
        expense: json['expense'].toString(),
        net: json['net'].toString(),
        count: json['count'] as int,
      );
}

class MonthComparison {
  const MonthComparison({
    required this.previousMonth,
    required this.previousExpense,
    required this.previousIncome,
    this.expenseChangePct,
    this.incomeChangePct,
  });

  /// "2026-10"
  final String previousMonth;
  final String previousExpense;
  final String previousIncome;

  /// Null quand le mois précédent n'a rien : une variation n'aurait pas de sens.
  final double? expenseChangePct;
  final double? incomeChangePct;

  factory MonthComparison.fromJson(Map<String, dynamic> json) {
    final previous = json['previous'] as Map<String, dynamic>;
    return MonthComparison(
      previousMonth: previous['month'] as String,
      previousExpense: previous['expense'].toString(),
      previousIncome: previous['income_confirmed'].toString(),
      expenseChangePct: (json['expense_change_pct'] as num?)?.toDouble(),
      incomeChangePct: (json['income_change_pct'] as num?)?.toDouble(),
    );
  }
}

class CategoryShare {
  const CategoryShare({
    required this.id,
    required this.code,
    required this.name,
    required this.isCommon,
    required this.amount,
    required this.sharePct,
  });

  final String? id;
  final String? code;
  final String? name;
  final bool isCommon;
  final String amount;
  final double sharePct;

  factory CategoryShare.fromJson(Map<String, dynamic> json) => CategoryShare(
        id: json['category_id'] as String?,
        code: json['code'] as String?,
        name: json['name'] as String?,
        isCommon: json['is_common'] as bool? ?? false,
        amount: json['amount'].toString(),
        sharePct: (json['share_pct'] as num).toDouble(),
      );
}

class DailyPoint {
  const DailyPoint({required this.date, required this.income, required this.expense});

  final DateTime date;
  final String income;
  final String expense;

  factory DailyPoint.fromJson(Map<String, dynamic> json) => DailyPoint(
        date: DateTime.parse(json['date'] as String),
        income: json['income'].toString(),
        expense: json['expense'].toString(),
      );
}

enum BudgetStatus {
  ok('OK'),
  exhausted('EXHAUSTED'),
  noDate('NO_DATE'),
  datePassed('DATE_PASSED');

  const BudgetStatus(this.api);

  final String api;

  static BudgetStatus fromApi(String value) =>
      BudgetStatus.values.firstWhere((status) => status.api == value, orElse: () => BudgetStatus.noDate);
}

/// Estimation indicative (à ne pas confondre avec les opérations réellement enregistrées).
class BudgetEstimate {
  const BudgetEstimate({
    required this.status,
    required this.available,
    required this.chargesIncluded,
    required this.reservedIncluded,
    this.chargesDue = '0',
    this.reserved = '0',
    this.debtsDue = '0',
    this.debtsIncluded = false,
    this.nextIncomeFromPayday = false,
    this.chargesUntil,
    this.perDay,
    this.daysLeft,
    this.nextIncomeDate,
  });

  final BudgetStatus status;
  final String available;
  final String? perDay;
  final int? daysLeft;
  final DateTime? nextIncomeDate;

  /// Faux tant que les charges récurrentes / les sommes réservées ne sont pas gérées.
  final bool chargesIncluded;
  final bool reservedIncluded;

  /// Charges à payer avant `chargesUntil` (prochain revenu, ou 30 jours si on ne le connaît pas).
  final String chargesDue;

  /// Somme mise de côté pour les objectifs actifs : déjà retranchée du disponible.
  final String reserved;

  /// Échéances de DETTES à verser avant `chargesUntil` (retards compris). Les créances n'y sont jamais.
  final String debtsDue;
  final bool debtsIncluded;

  /// La date du prochain revenu vient du jour de paie du profil (la date saisie était passée ou absente).
  final bool nextIncomeFromPayday;
  final DateTime? chargesUntil;

  factory BudgetEstimate.fromJson(Map<String, dynamic> json) {
    final assumptions = json['assumptions'] as Map<String, dynamic>;
    final next = json['next_income_date'];
    return BudgetEstimate(
      status: BudgetStatus.fromApi(json['status'] as String),
      available: json['available'].toString(),
      perDay: json['per_day']?.toString(),
      daysLeft: json['days_left'] as int?,
      nextIncomeDate: next == null ? null : DateTime.parse(next as String),
      chargesIncluded: assumptions['charges_included'] as bool? ?? false,
      reservedIncluded: assumptions['reserved_included'] as bool? ?? false,
      chargesDue: assumptions['charges_due']?.toString() ?? '0',
      reserved: assumptions['reserved']?.toString() ?? '0',
      debtsDue: assumptions['debts_due']?.toString() ?? '0',
      debtsIncluded: assumptions['debts_included'] as bool? ?? false,
      nextIncomeFromPayday: assumptions['next_income_from_payday'] as bool? ?? false,
      chargesUntil: assumptions['charges_until'] == null ? null : DateTime.parse(assumptions['charges_until'] as String),
    );
  }
}

class Dashboard {
  const Dashboard({
    required this.currency,
    required this.month,
    required this.balance,
    required this.totals,
    required this.comparison,
    required this.categories,
    required this.daily,
    required this.budget,
    this.debts = DebtsSummary.empty,
  });

  final String currency;

  /// "2026-11"
  final String month;
  final Balance balance;
  final MonthTotals totals;
  final MonthComparison comparison;
  final List<CategoryShare> categories;
  final List<DailyPoint> daily;
  final BudgetEstimate budget;

  /// À rembourser / à recevoir. Le « à recevoir » n'est jamais compté comme de l'argent disponible.
  final DebtsSummary debts;

  factory Dashboard.fromJson(Map<String, dynamic> json) => Dashboard(
        currency: json['currency'] as String,
        month: (json['period'] as Map<String, dynamic>)['month'] as String,
        balance: Balance.fromJson(json['balance'] as Map<String, dynamic>),
        totals: MonthTotals.fromJson(json['month'] as Map<String, dynamic>),
        comparison: MonthComparison.fromJson(json['comparison'] as Map<String, dynamic>),
        categories: (json['expense_by_category'] as List<dynamic>)
            .map((item) => CategoryShare.fromJson(item as Map<String, dynamic>))
            .toList(),
        daily: (json['daily'] as List<dynamic>)
            .map((item) => DailyPoint.fromJson(item as Map<String, dynamic>))
            .toList(),
        budget: BudgetEstimate.fromJson(json['budget'] as Map<String, dynamic>),
        debts: json['debts'] == null
            ? DebtsSummary.empty
            : DebtsSummary.fromJson(json['debts'] as Map<String, dynamic>),
      );
}
