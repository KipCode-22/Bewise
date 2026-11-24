import 'package:bewise/app.dart';
import 'package:bewise/core/config/server_address.dart';
import 'package:bewise/features/admin/data/admin_api.dart';
import 'package:bewise/features/admin/data/admin_models.dart';
import 'package:bewise/core/network/api_exception.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/core/utils/formatters.dart';
import 'package:bewise/core/theme/app_theme.dart';
import 'package:bewise/features/auth/data/auth_api.dart';
import 'package:bewise/features/auth/data/auth_models.dart';
import 'package:bewise/features/alerts/data/alerts_api.dart';
import 'package:bewise/features/analysis/data/analysis.dart';
import 'package:bewise/features/analysis/data/analysis_api.dart';
import 'package:bewise/features/alerts/data/app_alert.dart';
import 'package:bewise/features/categories/data/categories_api.dart';
import 'package:bewise/features/categories/data/category.dart';
import 'package:bewise/features/dashboard/data/dashboard.dart';
import 'package:bewise/features/dashboard/data/dashboard_api.dart';
import 'package:bewise/features/debts/data/debt.dart';
import 'package:bewise/features/debts/data/debts_api.dart';
import 'package:bewise/features/forecasts/data/forecast.dart';
import 'package:bewise/features/forecasts/data/forecasts_api.dart';
import 'package:bewise/features/goals/data/goals_api.dart';
import 'package:bewise/features/income/data/income_api.dart';
import 'package:bewise/features/income/data/income_insights.dart';
import 'package:bewise/features/goals/data/savings_goal.dart';
import 'package:bewise/features/recurring/data/recurring_api.dart';
import 'package:bewise/features/security/data/two_factor_api.dart';
import 'package:bewise/features/simulator/data/simulation.dart';
import 'package:bewise/features/simulator/data/simulator_api.dart';
import 'package:bewise/features/recurring/data/recurring_charge.dart';
import 'package:bewise/features/profile/application/profile_controller.dart';
import 'package:bewise/features/profile/data/profile.dart';
import 'package:bewise/features/profile/data/profile_api.dart';
import 'package:bewise/features/transactions/data/transaction.dart';
import 'package:bewise/features/transactions/data/transactions_api.dart';
import 'package:bewise/shared/models/flow_type.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FakeAuthApi implements AuthApi {
  FakeAuthApi({this.loginError, this.role = 'USER', this.otpCode});

  ApiException? loginError;
  final String role;

  /// Si défini, le compte a la double authentification : ce code est attendu.
  final String? otpCode;
  final List<String?> otps = [];
  int loginCalls = 0;
  int registerCalls = 0;
  int logoutCalls = 0;

  @override
  Future<TokenPair> login(String email, String password, {String? otp}) async {
    loginCalls++;
    otps.add(otp);
    if (loginError != null) throw loginError!;
    if (otpCode != null && otp == null) throw const ApiException(statusCode: 401, code: 'OTP_REQUIRED');
    if (otpCode != null && otp != otpCode) throw const ApiException(statusCode: 401, code: 'OTP_INVALID');
    return const TokenPair(accessToken: 'access', refreshToken: 'refresh');
  }

  @override
  Future<void> register(String email, String password) async => registerCalls++;

  @override
  Future<SessionUser> me() async => SessionUser(id: '1', email: 'alice@example.com', role: role);

  @override
  Future<void> forgotPassword(String email) async {}

  /// Mot de passe actuel du compte de test.
  static const currentPassword = 'Motdepasse123';
  int codeRequests = 0;
  final List<(String?, String?, String)> passwordChanges = [];

  @override
  Future<TokenPair> changePassword({String? currentPassword, String? code, required String newPassword}) async {
    if (currentPassword != null && currentPassword != FakeAuthApi.currentPassword) {
      throw const ApiException(statusCode: 400, code: 'WRONG_PASSWORD');
    }
    if (code != null && code != resetCode) throw const ApiException(statusCode: 400, code: 'INVALID_CODE');
    passwordChanges.add((currentPassword, code, newPassword));
    return const TokenPair(accessToken: 'access-2', refreshToken: 'refresh-2');
  }

  @override
  Future<void> requestPasswordCode() async => codeRequests++;

  /// Le « bon » code de réinitialisation, dans les tests.
  static const resetCode = '482915';
  final List<(String, String)> resets = [];

  @override
  Future<void> resetPassword(String email, String code, String newPassword) async {
    if (code != resetCode) throw const ApiException(statusCode: 400);
    resets.add((email, code));
  }

  @override
  Future<void> logout(String refreshToken) async => logoutCalls++;
}

class FakeProfileApi implements ProfileApi {
  Profile profile = const Profile(situation: null, currency: 'XAF', language: 'fr', onboardingCompleted: false);
  Map<String, dynamic>? lastUpdate;

  @override
  Future<Profile> fetch() async => profile;

  @override
  Future<Profile> update(Map<String, dynamic> changes) async {
    lastUpdate = changes;
    final situation = changes['situation'] as String? ?? profile.situation;
    final balance = changes['opening_balance'] as String? ?? profile.openingBalance;
    final balanceDate = changes['opening_balance_date'] != null
        ? DateTime.parse(changes['opening_balance_date'] as String)
        : profile.openingBalanceDate;
    final rawName = changes['display_name'] as String?;
    final displayName = changes.containsKey('display_name')
        ? ((rawName == null || rawName.trim().isEmpty) ? null : rawName.trim())
        : profile.displayName;
    profile = Profile(
      displayName: displayName,
      situation: situation,
      currency: profile.currency,
      language: changes['language'] as String? ?? profile.language,
      openingBalance: balance,
      openingBalanceDate: balanceDate,
      nextIncomeDate: changes.containsKey('next_income_date')
          ? (changes['next_income_date'] == null ? null : DateTime.parse(changes['next_income_date'] as String))
          : profile.nextIncomeDate,
      onboardingCompleted: situation != null && balance != null && balanceDate != null,
      debtsQuestionAnswered: (changes['debts_question_answered'] as bool?) ?? profile.debtsQuestionAnswered,
      incomeFrequency: changes.containsKey('income_frequency')
          ? changes['income_frequency'] as String?
          : profile.incomeFrequency,
      usualIncome: changes.containsKey('usual_income') ? changes['usual_income'] as String? : profile.usualIncome,
      payday: changes.containsKey('payday') ? changes['payday'] as int? : profile.payday,
      incomeSources: changes.containsKey('income_sources')
          ? (changes['income_sources'] as List).cast<String>()
          : profile.incomeSources,
    );
    return profile;
  }
}


Balance fakeBalance({String balance = '150000.00', String income = '0', String expense = '0', String expected = '0'}) {
  return Balance(
    currency: 'XAF',
    openingBalance: '150000.00',
    openingBalanceDate: DateTime(2026, 11, 1),
    incomeConfirmed: income,
    expense: expense,
    balance: balance,
    incomeExpected: expected,
  );
}

Transaction fakeExpense({String id = 'tx-1', String amount = '2500.00', String? description = 'Riz et poisson'}) {
  return Transaction(
    id: id,
    type: FlowType.expense,
    status: TxStatus.confirmed,
    amount: amount,
    occurredOn: DateTime.now(),
    category: const CategoryRef(id: 'c-food', code: 'food', name: 'Alimentation', isCommon: true),
    description: description,
  );
}

/// Fausses opérations en mémoire : enregistre ce que l'application envoie, pour le vérifier dans les tests.
class FakeTransactionsApi implements TransactionsApi {
  FakeTransactionsApi({List<Transaction>? items, Balance? balance})
      : items = items ?? <Transaction>[],
        balanceValue = balance ?? fakeBalance();

  List<Transaction> items;
  Balance balanceValue;
  TransactionFilter? lastFilter;
  final List<Map<String, dynamic>> created = [];
  final List<String> createKeys = [];
  final List<Map<String, dynamic>> updates = [];
  final List<String> deletedIds = [];

  @override
  Future<TransactionPage> list(TransactionFilter filter, {required int limit, required int offset}) async {
    lastFilter = filter;
    final filtered = items.where((tx) => filter.type == null || tx.type == filter.type).toList();
    return TransactionPage(
      items: filtered.skip(offset).take(limit).toList(),
      total: filtered.length,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<Transaction> create(Map<String, dynamic> body, {required String idempotencyKey}) async {
    created.add(body);
    createKeys.add(idempotencyKey);
    final tx = Transaction(
      id: 'new-${created.length}',
      type: FlowType.fromApi(body['type'] as String),
      status: TxStatus.fromApi((body['status'] as String?) ?? 'CONFIRMED'),
      amount: body['amount'] as String,
      occurredOn: DateTime.parse(body['occurred_on'] as String),
      description: body['description'] as String?,
    );
    items = [tx, ...items];
    return tx;
  }

  @override
  Future<Transaction> update(String id, Map<String, dynamic> changes) async {
    updates.add(changes);
    return items.firstWhere((tx) => tx.id == id);
  }

  @override
  Future<void> delete(String id) async {
    deletedIds.add(id);
    items = items.where((tx) => tx.id != id).toList();
  }

  @override
  Future<Balance> balance() async => balanceValue;
}

class FakeCategoriesApi implements CategoriesApi {
  final List<Category> categories = [
    const Category(id: 'c-food', code: 'food', name: 'Alimentation', type: FlowType.expense, isCommon: true),
    const Category(id: 'c-transport', code: 'transport', name: 'Transport', type: FlowType.expense, isCommon: true),
    const Category(id: 'c-salary', code: 'salary', name: 'Salaire', type: FlowType.income, isCommon: true),
  ];
  final List<String> createdNames = [];

  @override
  Future<List<Category>> list({FlowType? type, bool includeInactive = false}) async => categories
      .where((c) => (type == null || c.type == type) && (includeInactive || c.isActive))
      .toList();

  @override
  Future<Category> create({required String name, required FlowType type}) async {
    createdNames.add(name);
    final category = Category(id: 'p-${categories.length}', code: null, name: name, type: type, isCommon: false);
    categories.add(category);
    return category;
  }

  @override
  Future<Category> update(String id, Map<String, dynamic> changes) async {
    final index = categories.indexWhere((c) => c.id == id);
    final old = categories[index];
    categories[index] = Category(
      id: old.id,
      code: old.code,
      name: changes['name'] as String? ?? old.name,
      type: old.type,
      isCommon: old.isCommon,
      isActive: changes['is_active'] as bool? ?? old.isActive,
    );
    return categories[index];
  }
}


/// Tableau de bord type : 5 000 dépensés (4 000 en alimentation, 1 000 en transport) et 50 000 reçus.
Dashboard fakeDashboard({
  DateTime? month,
  BudgetStatus status = BudgetStatus.ok,
  String? reserved,
  String debtsDue = '0',
  DebtsSummary debts = DebtsSummary.empty,
}) {
  final now = today();
  final shown = month ?? DateTime(now.year, now.month);
  final previous = DateTime(shown.year, shown.month - 1);
  final ok = status == BudgetStatus.ok;
  return Dashboard(
    currency: 'XAF',
    month: monthKey(shown),
    balance: fakeBalance(balance: '195000.00', income: '50000.00', expense: '5000.00'),
    totals: const MonthTotals(
      incomeConfirmed: '50000.00',
      incomeExpected: '0.00',
      expense: '5000.00',
      net: '45000.00',
      count: 4,
    ),
    comparison: MonthComparison(
      previousMonth: monthKey(previous),
      previousExpense: '2000.00',
      previousIncome: '0.00',
      expenseChangePct: 150.0,
    ),
    categories: const [
      CategoryShare(id: 'c-food', code: 'food', name: 'Alimentation', isCommon: true, amount: '4000.00', sharePct: 80.0),
      CategoryShare(
        id: 'c-transport',
        code: 'transport',
        name: 'Transport',
        isCommon: true,
        amount: '1000.00',
        sharePct: 20.0,
      ),
    ],
    daily: [
      DailyPoint(date: DateTime(shown.year, shown.month, 1), income: '50000.00', expense: '4000.00'),
      DailyPoint(date: DateTime(shown.year, shown.month, 2), income: '0.00', expense: '1000.00'),
    ],
    budget: BudgetEstimate(
      status: status,
      available: '96000.00',
      perDay: ok ? '9600' : null,
      daysLeft: ok ? 10 : null,
      chargesIncluded: true,
      reservedIncluded: reserved != null,
      reserved: reserved ?? '0',
      chargesDue: '30000.00',
      debtsDue: debtsDue,
      debtsIncluded: true,
      chargesUntil: now.add(const Duration(days: 10)),
    ),
    debts: debts,
  );
}

class FakeDashboardApi implements DashboardApi {
  FakeDashboardApi({this.status = BudgetStatus.ok, this.reserved, this.debtsDue = '0', this.debts = DebtsSummary.empty});

  final BudgetStatus status;

  /// Échéances de dettes déduites du budget, et synthèse « à rembourser / à recevoir ».
  final String debtsDue;
  DebtsSummary debts;

  /// Somme mise de côté pour les objectifs (null : le serveur ne les gère pas encore).
  final String? reserved;

  /// Mois demandés, dans l'ordre : permet de vérifier la navigation et les rechargements.
  final List<String> requestedMonths = [];

  @override
  Future<Dashboard> fetch({required DateTime month}) async {
    requestedMonths.add(monthKey(month));
    return fakeDashboard(month: month, status: status, reserved: reserved, debtsDue: debtsDue, debts: debts);
  }
}


RecurringCharge fakeCharge({
  String id = 'ch-1',
  String name = 'Loyer',
  String amount = '50000.00',
  ChargeFrequency frequency = ChargeFrequency.monthly,
  int dueInDays = 5,
  bool active = true,
}) {
  final now = today();
  return RecurringCharge(
    id: id,
    name: name,
    amount: amount,
    frequency: frequency,
    nextDueDate: DateTime(now.year, now.month, now.day + dueInDays),
    isActive: active,
    category: const CategoryRef(id: 'c-transport', code: 'transport', name: 'Transport', isCommon: true),
  );
}

class PaidCall {
  const PaidCall(this.id, this.occurrence, this.amount, this.paidOn);

  final String id;
  final DateTime occurrence;
  final String? amount;
  final DateTime? paidOn;
}

/// Fausses charges en mémoire : enregistre ce que l'application envoie, pour le vérifier dans les tests.
class FakeRecurringApi implements RecurringApi {
  FakeRecurringApi({List<RecurringCharge>? charges}) : charges = charges ?? <RecurringCharge>[];

  List<RecurringCharge> charges;
  final List<Map<String, dynamic>> created = [];
  final List<Map<String, dynamic>> updates = [];
  final List<PaidCall> paid = [];
  final List<String> skippedIds = [];
  final List<String> deletedIds = [];

  RecurringCharge _replace(String id, RecurringCharge Function(RecurringCharge) change) {
    final updated = change(charges.firstWhere((c) => c.id == id));
    charges = [for (final c in charges) c.id == id ? updated : c];
    return updated;
  }

  RecurringCharge _advance(RecurringCharge c) => RecurringCharge(
        id: c.id,
        name: c.name,
        amount: c.amount,
        frequency: c.frequency,
        nextDueDate: DateTime(c.nextDueDate.year, c.nextDueDate.month + 1, c.nextDueDate.day),
        isActive: c.frequency != ChargeFrequency.once,
        category: c.category,
      );

  @override
  Future<List<RecurringCharge>> list({bool includeInactive = false}) async =>
      charges.where((c) => includeInactive || c.isActive).toList();

  @override
  Future<RecurringCharge> create(Map<String, dynamic> body) async {
    created.add(body);
    final charge = RecurringCharge(
      id: 'new-${created.length}',
      name: body['name'] as String,
      amount: body['amount'] as String,
      frequency: ChargeFrequency.fromApi(body['frequency'] as String),
      nextDueDate: DateTime.parse(body['next_due_date'] as String),
      isActive: true,
      category: CategoryRef(id: body['category_id'] as String, code: null, name: 'Catégorie', isCommon: true),
    );
    charges = [...charges, charge];
    return charge;
  }

  @override
  Future<RecurringCharge> update(String id, Map<String, dynamic> changes) async {
    updates.add({'id': id, ...changes});
    return _replace(
      id,
      (c) => RecurringCharge(
        id: c.id,
        name: (changes['name'] as String?) ?? c.name,
        amount: (changes['amount'] as String?) ?? c.amount,
        frequency: changes['frequency'] == null ? c.frequency : ChargeFrequency.fromApi(changes['frequency'] as String),
        nextDueDate:
            changes['next_due_date'] == null ? c.nextDueDate : DateTime.parse(changes['next_due_date'] as String),
        isActive: (changes['is_active'] as bool?) ?? c.isActive,
        category: c.category,
      ),
    );
  }

  @override
  Future<void> delete(String id) async {
    deletedIds.add(id);
    charges = charges.where((c) => c.id != id).toList();
  }

  @override
  Future<RecurringCharge> pay(String id, {required DateTime occurrenceDate, String? amount, DateTime? paidOn}) async {
    paid.add(PaidCall(id, occurrenceDate, amount, paidOn));
    return _replace(id, _advance);
  }

  @override
  Future<RecurringCharge> skip(String id, {required DateTime occurrenceDate}) async {
    skippedIds.add(id);
    return _replace(id, _advance);
  }
}


SavingsGoal fakeGoal({
  String id = 'g-1',
  String name = 'Ordinateur',
  String target = '300000.00',
  String saved = '0.00',
  GoalState state = GoalState.inProgress,
  bool archived = false,
  DateTime? deadline,
  GoalPriority priority = GoalPriority.medium,
  List<GoalContribution> contributions = const [],
}) {
  // Calculs réservés à la fausse API : le vrai mobile ne calcule jamais d'argent, c'est le serveur qui le fait.
  final savedNumber = double.parse(saved);
  final targetNumber = double.parse(target);
  return SavingsGoal(
    id: id,
    name: name,
    targetAmount: target,
    deadline: deadline,
    priority: priority,
    isArchived: archived,
    savedAmount: saved,
    remainingAmount: (targetNumber - savedNumber).clamp(0, double.infinity).toStringAsFixed(2),
    progressPct: targetNumber == 0 ? 0 : (savedNumber / targetNumber * 100).clamp(0, 100).toDouble(),
    state: state,
    contributions: contributions,
  );
}

class ContributionCall {
  const ContributionCall(this.id, this.kind, this.amount, this.idempotencyKey, this.contributedOn, this.note);

  final String id;
  final ContributionKind kind;
  final String amount;
  final String idempotencyKey;
  final DateTime? contributedOn;
  final String? note;
}

/// Faux objectifs en mémoire : enregistre ce que l'application envoie, pour le vérifier dans les tests.
class FakeGoalsApi implements GoalsApi {
  FakeGoalsApi({List<SavingsGoal>? goals}) : goals = goals ?? <SavingsGoal>[];

  List<SavingsGoal> goals;
  final List<Map<String, dynamic>> created = [];
  final List<Map<String, dynamic>> updates = [];
  final List<String> deletedIds = [];
  final List<ContributionCall> calls = [];

  SavingsGoal _byId(String id) => goals.firstWhere((g) => g.id == id);

  void _replace(SavingsGoal updated) => goals = [for (final g in goals) g.id == updated.id ? updated : g];

  @override
  Future<List<SavingsGoal>> list({bool includeArchived = false}) async =>
      goals.where((g) => includeArchived || !g.isArchived).toList();

  @override
  Future<SavingsGoal> get(String id) async => _byId(id);

  @override
  Future<SavingsGoal> create(Map<String, dynamic> body) async {
    created.add(body);
    final goal = fakeGoal(
      id: 'new-${created.length}',
      name: body['name'] as String,
      target: body['target_amount'] as String,
      priority: GoalPriority.fromApi((body['priority'] as String?) ?? 'MEDIUM'),
      deadline: body['deadline'] == null ? null : DateTime.parse(body['deadline'] as String),
    );
    goals = [...goals, goal];
    return goal;
  }

  @override
  Future<SavingsGoal> update(String id, Map<String, dynamic> changes) async {
    updates.add({'id': id, ...changes});
    final g = _byId(id);
    final updated = fakeGoal(
      id: g.id,
      name: (changes['name'] as String?) ?? g.name,
      target: (changes['target_amount'] as String?) ?? g.targetAmount,
      saved: g.savedAmount,
      state: g.state,
      archived: changes.containsKey('status') ? changes['status'] == 'ARCHIVED' : g.isArchived,
      deadline: changes.containsKey('deadline')
          ? (changes['deadline'] == null ? null : DateTime.parse(changes['deadline'] as String))
          : g.deadline,
      priority: changes['priority'] == null ? g.priority : GoalPriority.fromApi(changes['priority'] as String),
      contributions: g.contributions,
    );
    _replace(updated);
    return updated;
  }

  @override
  Future<void> delete(String id) async {
    deletedIds.add(id);
    goals = goals.where((g) => g.id != id).toList();
  }

  @override
  Future<SavingsGoal> contribute(
    String id, {
    required ContributionKind kind,
    required String amount,
    required String idempotencyKey,
    DateTime? contributedOn,
    String? note,
  }) async {
    calls.add(ContributionCall('c-${calls.length + 1}', kind, amount, idempotencyKey, contributedOn, note));
    final g = _byId(id);
    final delta = double.parse(amount) * (kind == ContributionKind.add ? 1 : -1);
    final updated = fakeGoal(
      id: g.id,
      name: g.name,
      target: g.targetAmount,
      saved: (double.parse(g.savedAmount) + delta).toStringAsFixed(2),
      state: g.state,
      archived: g.isArchived,
      deadline: g.deadline,
      priority: g.priority,
      contributions: [
        GoalContribution(id: 'c-${calls.length}', kind: kind, amount: amount, contributedOn: contributedOn ?? today(), note: note),
        ...g.contributions,
      ],
    );
    _replace(updated);
    return updated;
  }
}


Debt fakeDebt({
  String id = 'd-1',
  DebtDirection direction = DebtDirection.owed,
  String counterparty = 'Crédit du Sahel',
  CounterpartyType type = CounterpartyType.microfinance,
  String principal = '300000.00',
  String remaining = '200000.00',
  String capitalPaid = '100000.00',
  String interestPaid = '0.00',
  double progress = 33.3,
  DebtStatus status = DebtStatus.active,
  RepaymentMode mode = RepaymentMode.installments,
  String? rate = '24.000',
  String overdue = '0',
  int? daysOverdue,
  int? nextDueInDays = 5,
  String? nextDueAmount = '55000.00',
  String repaidBefore = '0',
  bool countedInBalance = true,
  List<DebtInstallment> schedule = const [],
  List<DebtPayment> payments = const [],
  List<SimilarCharge> similarCharges = const [],
}) {
  final now = today();
  return Debt(
    id: id,
    direction: direction,
    counterparty: counterparty,
    counterpartyType: type,
    principal: principal,
    borrowedOn: DateTime(now.year, now.month, now.day - 60),
    dueDate: DateTime(now.year, now.month + 6, now.day),
    interestRatePct: rate,
    repaymentMode: mode,
    repaidBeforeTracking: repaidBefore,
    status: status,
    remainingCapital: remaining,
    capitalPaid: capitalPaid,
    interestPaid: interestPaid,
    progressPct: progress,
    overdueAmount: overdue,
    daysOverdue: daysOverdue,
    nextDueDate: nextDueInDays == null ? null : DateTime(now.year, now.month, now.day + nextDueInDays),
    nextDueAmount: nextDueAmount,
    countedInBalance: countedInBalance,
    schedule: schedule,
    payments: payments,
    similarCharges: similarCharges,
  );
}

class DebtPaymentCall {
  const DebtPaymentCall(this.id, this.capital, this.interest, this.idempotencyKey, this.paidOn, this.note);

  final String id;
  final String capital;
  final String interest;
  final String idempotencyKey;
  final DateTime? paidOn;
  final String? note;
}

/// Fausses dettes en mémoire : enregistre ce que l'application envoie, pour le vérifier dans les tests.
class FakeDebtsApi implements DebtsApi {
  FakeDebtsApi({List<Debt>? debts, this.strategyResult}) : debts = debts ?? <Debt>[];

  List<Debt> debts;
  StrategyComparison? strategyResult;
  final List<Map<String, dynamic>> created = [];
  final List<String> createKeys = [];
  final List<Map<String, dynamic>> updates = [];
  final List<Map<String, dynamic>> schedules = [];
  final List<String> deletedIds = [];
  final List<DebtPaymentCall> payments = [];
  final List<String> cancelledPayments = [];
  final List<String?> strategyBudgets = [];

  /// Erreurs à lever, une par appel, avant de réussir (simule une coupure réseau).
  final List<ApiException> paymentErrors = [];

  Debt _byId(String id) => debts.firstWhere((d) => d.id == id);

  void _replace(Debt updated) => debts = [for (final d in debts) d.id == updated.id ? updated : d];

  @override
  Future<List<Debt>> list() async => debts;

  @override
  Future<Debt> get(String id) async => _byId(id);

  @override
  Future<Debt> create(Map<String, dynamic> body, {required String idempotencyKey}) async {
    created.add(body);
    createKeys.add(idempotencyKey);
    final debt = fakeDebt(
      id: 'new-${created.length}',
      direction: DebtDirection.fromApi(body['direction'] as String),
      counterparty: body['counterparty'] as String,
      principal: body['principal'] as String,
      remaining: body['principal'] as String,
      capitalPaid: '0',
      progress: 0,
      mode: RepaymentMode.fromApi(body['repayment_mode'] as String),
    );
    debts = [...debts, debt];
    return debt;
  }

  @override
  Future<Debt> update(String id, Map<String, dynamic> changes) async {
    updates.add({'id': id, ...changes});
    return _byId(id);
  }

  @override
  Future<Debt> replaceSchedule(String id, Map<String, dynamic> body) async {
    schedules.add({'id': id, ...body});
    return _byId(id);
  }

  @override
  Future<void> delete(String id) async {
    deletedIds.add(id);
    debts = debts.where((d) => d.id != id).toList();
  }

  @override
  Future<Debt> addPayment(
    String id, {
    required String capital,
    required String interest,
    required String idempotencyKey,
    DateTime? paidOn,
    String? note,
  }) async {
    payments.add(DebtPaymentCall(id, capital, interest, idempotencyKey, paidOn, note));
    if (paymentErrors.isNotEmpty) throw paymentErrors.removeAt(0);
    final d = _byId(id);
    final updated = fakeDebt(
      id: d.id,
      direction: d.direction,
      counterparty: d.counterparty,
      principal: d.principal,
      remaining: (double.parse(d.remainingCapital) - double.parse(capital)).toStringAsFixed(2),
      payments: [
        DebtPayment(id: 'p-${payments.length}', capital: capital, interest: interest, paidOn: paidOn ?? today(), note: note),
        ...d.payments,
      ],
    );
    _replace(updated);
    return updated;
  }

  @override
  Future<Debt> deletePayment(String id, String paymentId) async {
    cancelledPayments.add(paymentId);
    final d = _byId(id);
    final updated = fakeDebt(
      id: d.id,
      direction: d.direction,
      counterparty: d.counterparty,
      payments: d.payments.where((p) => p.id != paymentId).toList(),
    );
    _replace(updated);
    return updated;
  }

  @override
  Future<StrategyComparison> strategy({String? monthlyBudget}) async {
    strategyBudgets.add(monthlyBudget);
    return strategyResult ??
        StrategyComparison(
          monthlyBudget: monthlyBudget,
          minimumMonthly: '0',
          avalanche: const StrategyResult(kind: StrategyKind.avalanche, order: [], feasible: true, months: 0),
          snowball: const StrategyResult(kind: StrategyKind.snowball, order: [], feasible: true, months: 0),
        );
  }
}


/// Un scénario (achat maintenant ou plus tard) tel que le serveur le renvoie.
Map<String, dynamic> fakeScenarioJson({
  bool deferred = false,
  String assessment = 'COMFORTABLE',
  String perDay = '4000',
  String available = '40000',
  String paidAfter = '0',
  String? prepare,
  String? firstAfter,
  List<Map<String, dynamic>> goals = const [],
}) {
  final now = today();
  return {
    'timing': deferred ? 'DEFERRED' : 'IMMEDIATE',
    'purchase_date': toIsoDate(deferred ? now.add(const Duration(days: 10)) : now),
    'paid_before_horizon': deferred ? '0' : '30000',
    'paid_after_horizon': paidAfter,
    'available_after': available,
    'per_day_after': perDay,
    'projected_balance': '50000',
    'assessment': assessment,
    'factors': [
      {'code': 'available_before', 'value': '70000', 'kind': 'money'},
      {'code': 'available_after', 'value': available, 'kind': 'money'},
    ],
    'goals': goals,
    'prepare_per_day': prepare,
    'per_day_if_preparing': prepare == null ? null : '4000',
    'first_payment_after': firstAfter,
  };
}

/// Réponse type de « Et si j'achète ? » : un téléphone à 30 000, confortable maintenant et plus tard.
Map<String, dynamic> fakeSimulationJson({
  List<Map<String, dynamic>>? options,
  List<Map<String, dynamic>> suggestions = const [],
  bool essential = false,
}) {
  final now = today();
  return {
    'currency': 'XAF',
    'as_of': toIsoDate(now),
    'horizon': toIsoDate(now.add(const Duration(days: 10))),
    'horizon_is_next_income': true,
    'name': 'Téléphone',
    'amount': '30000',
    'essential': essential,
    'category': null,
    'deferred_date': toIsoDate(now.add(const Duration(days: 10))),
    'baseline': {
      'balance': '100000',
      'charges_due': '20000',
      'debts_due': '0',
      'reserved': '10000',
      'available': '70000',
      'per_day': '7000',
      'days_left': 10,
      'projected_balance': '80000',
    },
    'average_daily_expense': '5000',
    'options': options ??
        [
          {
            'kind': 'CASH',
            'count': 1,
            'frequency': 'MONTHLY',
            'interest_rate_pct': null,
            'total_cost': '30000',
            'interest': '0',
            'installment_amount': null,
            'goal_id': null,
            'goal_name': null,
            'goal_used': '0',
            'goal_progress_after': null,
            'immediate': fakeScenarioJson(),
            'deferred': fakeScenarioJson(
              deferred: true,
              perDay: '7000',
              available: '70000',
              paidAfter: '30000',
              prepare: '3000',
              firstAfter: toIsoDate(now.add(const Duration(days: 10))),
            ),
          },
        ],
    'suggestions': suggestions,
    'hypotheses': [
      {'code': 'BALANCE_FROM_RECORDS', 'value': '100000', 'kind': 'money'},
      {'code': 'HORIZON_NEXT_INCOME', 'value': toIsoDate(now.add(const Duration(days: 10))), 'kind': 'date'},
    ],
  };
}

Map<String, dynamic> fakeSavingsJson({bool sufficient = true, bool essential = true}) => {
      'currency': 'XAF',
      'as_of': toIsoDate(today()),
      'category': {'id': 'c-food', 'code': 'food', 'name': 'Alimentation', 'is_common': true},
      'essential': essential,
      'reduction_pct': 15,
      'sufficient_history': sufficient,
      'history_days': sufficient ? 120 : 12,
      'window_days': sufficient ? 90 : 12,
      'category_spent': '90000',
      'monthly_average': sufficient ? '30000' : '0',
      'monthly_saving': sufficient ? '4500' : '0',
      'goals': sufficient
          ? [
              {'goal_id': 'g-1', 'name': 'Ordinateur', 'remaining': '20000', 'months': 5},
            ]
          : [],
      'purchase_amount': null,
      'purchase_months': null,
      'hypotheses': [
        {'code': 'ESTIMATE_NOT_GUARANTEED'},
      ],
    };

/// Faux simulateur : renvoie les réponses préparées et garde les demandes envoyées.
class FakeSimulatorApi implements SimulatorApi {
  FakeSimulatorApi({Map<String, dynamic>? purchaseJson, Map<String, dynamic>? savingsJson})
      : purchaseJson = purchaseJson ?? fakeSimulationJson(),
        savingsJson = savingsJson ?? fakeSavingsJson();

  Map<String, dynamic> purchaseJson;
  Map<String, dynamic> savingsJson;
  final List<Map<String, dynamic>> purchaseRequests = [];
  final List<Map<String, dynamic>> savingsRequests = [];
  ApiException? error;

  @override
  Future<PurchaseSimulation> purchase(Map<String, dynamic> body) async {
    purchaseRequests.add(body);
    if (error != null) throw error!;
    return PurchaseSimulation.fromJson(purchaseJson);
  }

  @override
  Future<SavingsScenario> savings(Map<String, dynamic> body) async {
    savingsRequests.add(body);
    if (error != null) throw error!;
    return SavingsScenario.fromJson(savingsJson);
  }
}


/// Prévisions complètes : 30 jours de solde, de 150 000 vers 120 000, avec un revenu attendu dans 5 jours.
Map<String, dynamic> fakeForecastJson({String risk = 'NONE', bool sufficient = true, bool rising = true}) {
  final now = today();
  if (!sufficient) {
    return {
      'currency': 'XAF',
      'as_of': toIsoDate(now),
      'sufficient_history': false,
      'history_days': 12,
      'window_days': 12,
      'uncertainty': null,
      'variability_pct': null,
      'daily_average': null,
      'week': null,
      'month': null,
      'balance': null,
      'rising_categories': [],
      'savings_capacity': null,
      'hypotheses': [
        {'code': 'HISTORY_TOO_SHORT', 'value': '30', 'kind': 'number'},
      ],
    };
  }
  Map<String, dynamic> range(String low, String mid, String high) => {'low': low, 'mid': mid, 'high': high};
  return {
    'currency': 'XAF',
    'as_of': toIsoDate(now),
    'sufficient_history': true,
    'history_days': 120,
    'window_days': 90,
    'uncertainty': 'MEDIUM',
    'variability_pct': 34.8,
    'daily_average': '1000',
    'week': {
      'date_from': toIsoDate(now.add(const Duration(days: 1))),
      'date_to': toIsoDate(now.add(const Duration(days: 7))),
      'already_spent': '0',
      'variable': range('5000', '7000', '9000'),
      'scheduled': '20000',
      'total': range('25000', '27000', '29000'),
    },
    'month': {
      'date_from': toIsoDate(DateTime(now.year, now.month)),
      'date_to': toIsoDate(DateTime(now.year, now.month + 1, 0)),
      'already_spent': '40000',
      'variable': range('8000', '10000', '12000'),
      'scheduled': '50000',
      'total': range('98000', '100000', '102000'),
    },
    'balance': {
      'start': '150000',
      'points': [
        for (var i = 1; i <= 30; i++)
          {
            'date': toIsoDate(now.add(Duration(days: i))),
            'low': '${150000 - 1200 * i}',
            'mid': '${150000 - 1000 * i}',
            'high': '${150000 - 800 * i}',
            'with_expected': '${150000 - 1000 * i + (i >= 5 ? 40000 : 0)}',
          },
      ],
      'lowest_date': toIsoDate(now.add(const Duration(days: 30))),
      'lowest': '120000',
      'risk': risk,
      'risk_date': risk == 'NONE' ? null : toIsoDate(now.add(const Duration(days: 12))),
    },
    'rising_categories': rising
        ? [
            {
              'category_id': 'c-food',
              'code': 'food',
              'name': 'Alimentation',
              'recent_monthly': '30000',
              'previous_monthly': '20000',
              'change_pct': 50.0,
            },
            {
              'category_id': 'c-x',
              'code': 'leisure',
              'name': 'Loisirs',
              'recent_monthly': '12000',
              'previous_monthly': '0',
              'change_pct': null,
            },
          ]
        : [],
    'savings_capacity': {
      'income': '150000',
      'expense': '110000',
      'debt_paid': '20000',
      'monthly': range('10000', '20000', '30000'),
      'goals_monthly_effort': '25000',
      'covers_goals': false,
    },
    'hypotheses': [
      {'code': 'WINDOW_DAYS', 'value': '90', 'kind': 'number'},
      {'code': 'NO_EXPECTED_INCOME_IN_MAIN_CURVE'},
      {'code': 'NEXT_INCOME_AMOUNT_UNKNOWN', 'value': toIsoDate(now.add(const Duration(days: 9))), 'kind': 'date'},
    ],
  };
}

/// Fausses prévisions. Par défaut : historique insuffisant, pour que l'accueil des autres tests ne change pas.
class FakeForecastsApi implements ForecastsApi {
  FakeForecastsApi({Map<String, dynamic>? json}) : json = json ?? fakeForecastJson(sufficient: false);

  Map<String, dynamic> json;
  int calls = 0;

  @override
  Future<Forecast> fetch() async {
    calls++;
    return Forecast.fromJson(json);
  }
}


/// Analyse type : 90 jours, un taxi chaque semaine, des beignets, une fête, des loisirs.
Map<String, dynamic> fakeAnalysisJson({bool sufficient = true}) {
  final now = today();
  if (!sufficient) {
    return {
      'currency': 'XAF',
      'as_of': toIsoDate(now),
      'sufficient_history': false,
      'history_days': 10,
      'window_days': 10,
      'total_spent': null,
      'averages': null,
      'top_categories': [],
      'evolution': [],
      'expense_change_pct': null,
      'rising_categories': [],
      'recurring_patterns': [],
      'small_purchases': [],
      'unusual_expenses': [],
      'saving_opportunities': [],
      'hypotheses': [
        {'code': 'HISTORY_TOO_SHORT', 'value': '30', 'kind': 'number'},
      ],
    };
  }
  Map<String, dynamic> cat(String id, String code, String name) => {'category_id': id, 'code': code, 'name': name};
  return {
    'currency': 'XAF',
    'as_of': toIsoDate(now),
    'sufficient_history': true,
    'history_days': 120,
    'window_days': 90,
    'total_spent': '147000',
    'averages': {'daily': '1633', 'weekly': '11433', 'monthly': '49000'},
    'top_categories': [
      {...cat('c-food', 'food', 'Alimentation'), 'amount': '105000', 'share_pct': 71.4, 'monthly': '35000', 'essential': true},
      {...cat('c-leisure', 'leisure', 'Loisirs'), 'amount': '36000', 'share_pct': 24.5, 'monthly': '12000', 'essential': false},
    ],
    'evolution': [
      {'date_from': toIsoDate(now.subtract(const Duration(days: 89))), 'date_to': toIsoDate(now.subtract(const Duration(days: 60))), 'income': '150000', 'expense': '45000'},
      {'date_from': toIsoDate(now.subtract(const Duration(days: 59))), 'date_to': toIsoDate(now.subtract(const Duration(days: 30))), 'income': '150000', 'expense': '45000'},
      {'date_from': toIsoDate(now.subtract(const Duration(days: 29))), 'date_to': toIsoDate(now), 'income': '150000', 'expense': '57000'},
    ],
    'expense_change_pct': 26.7,
    'rising_categories': [],
    'recurring_patterns': [
      {
        ...cat('c-transport', 'transport', 'Transport'),
        'label': 'Taxi moto',
        'typical_amount': '1000',
        'frequency': 'WEEKLY',
        'count': 6,
        'monthly_cost': '4333',
        'last_date': toIsoDate(now.subtract(const Duration(days: 3))),
      },
    ],
    'small_purchases': [
      {...cat('c-food', 'food', 'Alimentation'), 'threshold': '200', 'per_month': '10', 'monthly_total': '2000', 'typical_amount': '200'},
    ],
    'unusual_expenses': [
      {
        ...cat('c-food', 'food', 'Alimentation'),
        'day': toIsoDate(now.subtract(const Duration(days: 1))),
        'amount': '15000',
        'description': 'Fête de famille',
        'usual_amount': '3000',
        'times': 5.0,
      },
    ],
    'saving_opportunities': [
      {...cat('c-leisure', 'leisure', 'Loisirs'), 'monthly': '12000', 'reduction_pct': 10, 'estimated_saving': '1200'},
    ],
    'hypotheses': [
      {'code': 'WINDOW_DAYS', 'value': '90', 'kind': 'number'},
      {'code': 'ESSENTIALS_PROTECTED'},
    ],
  };
}

class FakeAnalysisApi implements AnalysisApi {
  FakeAnalysisApi({Map<String, dynamic>? json}) : json = json ?? fakeAnalysisJson();

  Map<String, dynamic> json;

  @override
  Future<Analysis> fetch() async => Analysis.fromJson(json);
}


/// Revenus très variables d'un commerçant : référence prudente 90 000, loyer couvert, alimentation non couverte.
Map<String, dynamic> fakeIncomeJson({bool sufficient = true, bool low = false}) {
  final now = today();
  Map<String, dynamic> month(int index, String total) => {
        'date_from': toIsoDate(now.subtract(Duration(days: 30 * index + 29))),
        'date_to': toIsoDate(now.subtract(Duration(days: 30 * index))),
        'total': total,
        'entries': 3,
      };
  if (!sufficient) {
    return {
      'currency': 'XAF',
      'as_of': toIsoDate(now),
      'situation': 'STUDENT',
      'income_frequency': null,
      'usual_income': null,
      'payday': null,
      'income_sources': [],
      'sufficient_history': false,
      'reference_from_declared': false,
      'months': [],
      'average': null,
      'reference': null,
      'lowest': null,
      'highest': null,
      'regularity': null,
      'variability_pct': null,
      'entries_per_month': null,
      'low_income_period': false,
      'essentials': [],
      'essential_monthly': '0',
      'reference_daily_budget': null,
      'reserve': null,
      'goal_plan': null,
      'hypotheses': [
        {'code': 'HISTORY_TOO_SHORT', 'value': '30', 'kind': 'number'},
      ],
    };
  }
  return {
    'currency': 'XAF',
    'as_of': toIsoDate(now),
    'situation': 'ENTREPRENEUR',
    'income_frequency': 'IRREGULAR',
    'usual_income': null,
    'payday': null,
    'income_sources': ['BUSINESS'],
    'sufficient_history': true,
    'reference_from_declared': false,
    'months': [month(0, low ? '20000' : '90000'), month(1, '130000'), month(2, '40000'), month(3, '220000')],
    'average': '120000',
    'reference': '90000',
    'lowest': '40000',
    'highest': '220000',
    'regularity': 'VERY_VARIABLE',
    'variability_pct': 61.2,
    'entries_per_month': '3.0',
    'low_income_period': low,
    'essentials': [
      {'kind': 'CHARGE', 'label': 'Loyer', 'code': 'housing', 'monthly': '50000', 'covered': true},
      {'kind': 'SPENDING', 'label': 'Alimentation', 'code': 'food', 'monthly': '45000', 'covered': false},
    ],
    'essential_monthly': '95000',
    'reference_daily_budget': '0',
    'reserve': {
      'target': '570000',
      'months': 6,
      'current': '0',
      'surplus_last_month': '0',
      'suggested_monthly': '0',
      'goal_id': null,
    },
    'goal_plan': {
      'capacity': '10000',
      'required': '75000',
      'fits': false,
      'proposals': [
        {
          'goal_id': 'g-1',
          'name': 'Scolarité',
          'current_deadline': toIsoDate(now.add(const Duration(days: 60))),
          'current_monthly': '30000',
          'proposed_deadline': toIsoDate(now.add(const Duration(days: 180))),
          'proposed_monthly': '10000',
        },
      ],
    },
    'hypotheses': [
      {'code': 'MONTHS_OBSERVED', 'value': '4', 'kind': 'number'},
      {'code': 'GOALS_NEED_CONSENT'},
    ],
  };
}

class FakeIncomeApi implements IncomeApi {
  FakeIncomeApi({Map<String, dynamic>? json}) : json = json ?? fakeIncomeJson();

  Map<String, dynamic> json;
  int calls = 0;

  @override
  Future<IncomeInsights> insights() async {
    calls++;
    return IncomeInsights.fromJson(json);
  }
}


/// Fausse double authentification : le « bon » code est toujours 123456.
class FakeTwoFactorApi implements TwoFactorApi {
  FakeTwoFactorApi({this.enabled = false, this.required = false});

  bool enabled;
  bool required;
  int setupCalls = 0;
  final List<String> codes = [];

  TwoFactorStatus get _status => TwoFactorStatus(enabled: enabled, required: required);

  @override
  Future<TwoFactorStatus> status() async => _status;

  @override
  Future<TwoFactorSetup> setup() async {
    setupCalls++;
    return const TwoFactorSetup(secret: 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP', otpauthUri: 'otpauth://totp/beWise:alice');
  }

  @override
  Future<TwoFactorStatus> enable(String code) async {
    codes.add(code);
    if (code != '123456') throw const ApiException(statusCode: 422, code: 'OTP_INVALID');
    enabled = true;
    return _status;
  }

  @override
  Future<TwoFactorStatus> disable(String code) async {
    codes.add(code);
    if (code != '123456') throw const ApiException(statusCode: 422, code: 'OTP_INVALID');
    enabled = false;
    return _status;
  }
}

/// Faux espace d'administration : des comptes, des statistiques, le journal, des paramètres. Aucune donnée financière.
class FakeAdminApi implements AdminApi {
  FakeAdminApi() {
    accounts = [
      AdminUser(id: 'u-1', email: 'alice@example.com', role: 'USER', isActive: true, createdAt: DateTime(2026, 9, 1), lastLoginAt: DateTime(2026, 11, 20), lastSeenAt: DateTime.now()),
      AdminUser(id: 'u-2', email: 'bob@example.com', role: 'USER', isActive: false, createdAt: DateTime(2026, 10, 1)),
      AdminUser(id: 'u-3', email: 'admin@example.com', role: 'ADMIN', isActive: true, createdAt: DateTime(2026, 8, 1)),
    ];
  }

  late List<AdminUser> accounts;

  /// Si défini, la vue globale échoue avec cette erreur (ex. double authentification exigée).
  ApiException? statsError;
  final List<(String, bool)> statusChanges = [];
  final List<(String, String)> supportRequests = [];
  final List<Map<String, Object?>> settingsUpdates = [];
  final List<(String, String)> createdCategories = [];
  final List<(String, Map<String, dynamic>)> categoryUpdates = [];
  final List<String?> auditFilters = [];
  final Map<String, Object?> _settings = {
    'default_currency': 'XAF',
    'default_language': 'fr',
    'charge_due_soon_days': 3,
    'notifications_enabled': true,
  };

  @override
  Future<AdminStats> stats() async {
    if (statsError != null) throw statsError!;
    return _stats();
  }

  AdminStats _stats() => AdminStats.fromJson({
        'users_total': 3,
        'users_active': 2,
        'users_suspended': 1,
        'admins': 1,
        'new_users_30d': 1,
        'active_users_30d': 2,
        'onboarding_completed': 2,
        'transactions_total': 120,
        'transactions_30d': 40,
        'goals_active': 4,
        'debts_open': 2,
        'recurring_active': 5,
        'signups_by_month': [
          for (var m = 6; m <= 11; m++) {'month': '2026-${m.toString().padLeft(2, '0')}', 'count': m - 5},
        ],
        'online_now': 7,
        'active_24h': 15,
        'active_7d': 31,
        'active_sessions': 44,
        'two_factor_enabled': 1,
        'security_24h': {'login_failed': 9, 'login_blocked': 2, 'password_resets': 3, 'password_changed': 1},
        'situations': [
          {'situation': 'STUDENT', 'count': 2},
          {'situation': 'NONE', 'count': 1},
        ],
      });

  @override
  Future<List<AdminUser>> users({String? query, bool? active}) async =>
      accounts.where((u) => query == null || query.isEmpty || u.email.contains(query.toLowerCase())).toList();

  @override
  Future<void> setStatus(String userId, {required bool active}) async {
    statusChanges.add((userId, active));
    accounts = [
      for (final u in accounts)
        u.id == userId
            ? AdminUser(id: u.id, email: u.email, role: u.role, isActive: active, createdAt: u.createdAt, lastLoginAt: u.lastLoginAt)
            : u,
    ];
  }

  @override
  Future<SupportInfo> supportAccess(String userId, {required String reason}) async {
    supportRequests.add((userId, reason));
    final user = accounts.firstWhere((u) => u.id == userId);
    return SupportInfo(
      user: user,
      situation: 'STUDENT',
      onboardingCompleted: true,
      transactions: 42,
      goals: 2,
      debts: 1,
      recurringCharges: 3,
      firstActivity: DateTime(2026, 9, 2),
      lastActivity: DateTime(2026, 11, 20),
    );
  }

  @override
  Future<List<AuditEntry>> auditLogs({String? action, int limit = 50, int offset = 0}) async {
    auditFilters.add(action);
    final all = [
      AuditEntry(
        id: 'a-1',
        action: 'ADMIN_SUPPORT_ACCESS',
        actorEmail: 'admin@example.com',
        targetEmail: 'alice@example.com',
        details: const {'reason': 'Ticket 42 : opérations invisibles'},
        createdAt: DateTime(2026, 11, 21),
      ),
      AuditEntry(id: 'a-2', action: 'LOGIN_SUCCESS', actorEmail: 'alice@example.com', targetEmail: 'alice@example.com', createdAt: DateTime(2026, 11, 20)),
    ];
    return all.where((e) => action == null || e.action == action).toList();
  }

  @override
  Future<List<AppSettingItem>> settings() async => [
        AppSettingItem(key: 'default_currency', kind: 'currency', value: _settings['default_currency'], defaultValue: 'XAF'),
        AppSettingItem(key: 'default_language', kind: 'language', value: _settings['default_language'], defaultValue: 'fr'),
        AppSettingItem(key: 'charge_due_soon_days', kind: 'int', value: _settings['charge_due_soon_days'], defaultValue: 3, minimum: 1, maximum: 14),
        AppSettingItem(key: 'notifications_enabled', kind: 'bool', value: _settings['notifications_enabled'], defaultValue: true),
      ];

  @override
  Future<List<AppSettingItem>> updateSettings(Map<String, Object?> values) async {
    settingsUpdates.add(values);
    _settings.addAll(values);
    return settings();
  }

  final List<Category> _categories = [
    const Category(id: 'c-food', code: 'food', name: 'Alimentation', type: FlowType.expense, isCommon: true),
    const Category(id: 'c-salary', code: 'salary', name: 'Salaire', type: FlowType.income, isCommon: true),
  ];

  @override
  Future<List<Category>> commonCategories() async => _categories;

  @override
  Future<Category> createCommonCategory({required String name, required String type}) async {
    createdCategories.add((name, type));
    final category = Category(id: 'c-new', code: null, name: name, type: FlowType.fromApi(type), isCommon: true);
    _categories.add(category);
    return category;
  }

  @override
  Future<Category> updateCommonCategory(String id, Map<String, dynamic> changes) async {
    categoryUpdates.add((id, changes));
    return _categories.firstWhere((c) => c.id == id);
  }
}


AppAlert fakeAlert({
  String key = 'charge_overdue:ch-1:2026-11-10',
  String type = 'CHARGE_OVERDUE',
  AlertSeverity severity = AlertSeverity.high,
  String? name = 'Loyer',
  String? amount = '50000.00',
  int? days = 3,
  List<AlertFactor>? factors,
}) {
  return AppAlert(
    key: key,
    type: type,
    severity: severity,
    subjectName: name,
    amount: amount,
    days: days,
    factors: factors ??
        const [
          AlertFactor(code: 'amount', value: '50000.00', kind: 'money'),
          AlertFactor(code: 'days_overdue', value: '3', kind: 'number'),
        ],
  );
}

/// Fausses alertes : les alertes masquées ne sont plus renvoyées, comme avec le vrai serveur.
class FakeAlertsApi implements AlertsApi {
  FakeAlertsApi({List<AppAlert>? alerts}) : alerts = alerts ?? <AppAlert>[];

  List<AppAlert> alerts;
  final List<String> dismissedKeys = [];

  @override
  Future<List<AppAlert>> list({bool includeDismissed = false}) async =>
      alerts.where((a) => includeDismissed || !dismissedKeys.contains(a.key)).toList();

  @override
  Future<void> dismiss(String key) async {
    if (!dismissedKeys.contains(key)) dismissedKeys.add(key);
  }
}

/// Profil déjà configuré : l'application démarre directement sur l'accueil.
FakeProfileApi completedProfileApi() => FakeProfileApi()
  ..profile = Profile(
    situation: 'STUDENT',
    currency: 'XAF',
    language: 'fr',
    onboardingCompleted: true,
    openingBalance: '150000.00',
    openingBalanceDate: DateTime(2026, 11, 1),
  );

/// Application complète avec de fausses API : aucun réseau, aucune police à télécharger.
Widget buildTestApp({
  required FakeAuthApi auth,
  required FakeProfileApi profile,
  TokenStorage? storage,
  TransactionsApi? transactions,
  CategoriesApi? categories,
  DashboardApi? dashboard,
  RecurringApi? recurring,
  GoalsApi? goals,
  AlertsApi? alerts,
  DebtsApi? debts,
  SimulatorApi? simulator,
  ForecastsApi? forecasts,
  AnalysisApi? analysis,
  IncomeApi? income,
  AdminApi? admin,
  TwoFactorApi? twoFactor,
  ServerAddressStore? serverStore,
  ServerCheck? serverCheck,
}) {
  return ProviderScope(
    overrides: [
      authApiProvider.overrideWithValue(auth),
      profileApiProvider.overrideWithValue(profile),
      // Par défaut, de fausses opérations : l'accueil ne contacte jamais un vrai serveur dans les tests.
      transactionsApiProvider.overrideWithValue(transactions ?? FakeTransactionsApi()),
      categoriesApiProvider.overrideWithValue(categories ?? FakeCategoriesApi()),
      dashboardApiProvider.overrideWithValue(dashboard ?? FakeDashboardApi()),
      recurringApiProvider.overrideWithValue(recurring ?? FakeRecurringApi()),
      goalsApiProvider.overrideWithValue(goals ?? FakeGoalsApi()),
      // Par défaut, aucune alerte : l'accueil ne contacte jamais un vrai serveur dans les tests.
      alertsApiProvider.overrideWithValue(alerts ?? FakeAlertsApi()),
      debtsApiProvider.overrideWithValue(debts ?? FakeDebtsApi()),
      simulatorApiProvider.overrideWithValue(simulator ?? FakeSimulatorApi()),
      forecastsApiProvider.overrideWithValue(forecasts ?? FakeForecastsApi()),
      analysisApiProvider.overrideWithValue(analysis ?? FakeAnalysisApi()),
      incomeApiProvider.overrideWithValue(income ?? FakeIncomeApi()),
      adminApiProvider.overrideWithValue(admin ?? FakeAdminApi()),
      twoFactorApiProvider.overrideWithValue(twoFactor ?? FakeTwoFactorApi()),
      tokenStorageProvider.overrideWithValue(storage ?? InMemoryTokenStorage()),
      appLocaleProvider.overrideWithValue(const Locale('fr')),
      brandFontsProvider.overrideWithValue(false),
      serverAddressStoreProvider.overrideWithValue(serverStore ?? InMemoryServerAddressStore()),
      serverCheckProvider.overrideWithValue(serverCheck ?? (_) async => true),
    ],
    child: const BeWiseApp(),
  );
}
