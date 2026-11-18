import 'package:bewise/app.dart';
import 'package:bewise/core/network/api_exception.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/core/utils/formatters.dart';
import 'package:bewise/core/theme/app_theme.dart';
import 'package:bewise/features/auth/data/auth_api.dart';
import 'package:bewise/features/auth/data/auth_models.dart';
import 'package:bewise/features/categories/data/categories_api.dart';
import 'package:bewise/features/categories/data/category.dart';
import 'package:bewise/features/dashboard/data/dashboard.dart';
import 'package:bewise/features/dashboard/data/dashboard_api.dart';
import 'package:bewise/features/recurring/data/recurring_api.dart';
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
  FakeAuthApi({this.loginError, this.role = 'USER'});

  ApiException? loginError;
  final String role;
  int loginCalls = 0;
  int registerCalls = 0;
  int logoutCalls = 0;

  @override
  Future<TokenPair> login(String email, String password) async {
    loginCalls++;
    if (loginError != null) throw loginError!;
    return const TokenPair(accessToken: 'access', refreshToken: 'refresh');
  }

  @override
  Future<void> register(String email, String password) async => registerCalls++;

  @override
  Future<SessionUser> me() async => SessionUser(id: '1', email: 'alice@example.com', role: role);

  @override
  Future<void> forgotPassword(String email) async {}

  @override
  Future<void> resetPassword(String token, String newPassword) async {}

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
Dashboard fakeDashboard({DateTime? month, BudgetStatus status = BudgetStatus.ok}) {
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
      reservedIncluded: false,
      chargesDue: '30000.00',
      chargesUntil: now.add(const Duration(days: 10)),
    ),
  );
}

class FakeDashboardApi implements DashboardApi {
  FakeDashboardApi({this.status = BudgetStatus.ok});

  final BudgetStatus status;

  /// Mois demandés, dans l'ordre : permet de vérifier la navigation et les rechargements.
  final List<String> requestedMonths = [];

  @override
  Future<Dashboard> fetch({required DateTime month}) async {
    requestedMonths.add(monthKey(month));
    return fakeDashboard(month: month, status: status);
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
      tokenStorageProvider.overrideWithValue(storage ?? InMemoryTokenStorage()),
      appLocaleProvider.overrideWithValue(const Locale('fr')),
      brandFontsProvider.overrideWithValue(false),
    ],
    child: const BeWiseApp(),
  );
}
