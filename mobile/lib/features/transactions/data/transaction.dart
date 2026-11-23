import '../../../core/utils/formatters.dart';
import '../../../shared/models/flow_type.dart';

enum TxStatus {
  confirmed('CONFIRMED'),
  expected('EXPECTED');

  const TxStatus(this.api);

  final String api;

  static TxStatus fromApi(String value) =>
      TxStatus.values.firstWhere((status) => status.api == value, orElse: () => TxStatus.confirmed);
}

enum PaymentMethod {
  cash('CASH'),
  mobileMoney('MOBILE_MONEY'),
  bank('BANK'),
  card('CARD'),
  other('OTHER');

  const PaymentMethod(this.api);

  final String api;

  static PaymentMethod? fromApi(String? value) {
    for (final method in PaymentMethod.values) {
      if (method.api == value) return method;
    }
    return null;
  }
}

/// Résumé de la catégorie renvoyé avec chaque opération (pas besoin d'un second appel).
class CategoryRef {
  const CategoryRef({required this.id, required this.code, required this.name, required this.isCommon});

  final String id;
  final String? code;
  final String name;
  final bool isCommon;

  factory CategoryRef.fromJson(Map<String, dynamic> json) => CategoryRef(
        id: json['id'] as String,
        code: json['code'] as String?,
        name: json['name'] as String,
        isCommon: json['is_common'] as bool? ?? false,
      );
}

class Transaction {
  const Transaction({
    required this.id,
    required this.type,
    required this.status,
    required this.amount,
    required this.occurredOn,
    this.category,
    this.description,
    this.source,
    this.paymentMethod,
  });

  final String id;
  final FlowType type;
  final TxStatus status;

  /// Texte ("2500.00") : le mobile n'additionne jamais de montants, le serveur calcule.
  final String amount;
  final DateTime occurredOn;
  final CategoryRef? category;
  final String? description;
  final String? source;
  final PaymentMethod? paymentMethod;

  bool get isExpected => status == TxStatus.expected;

  factory Transaction.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    return Transaction(
      id: json['id'] as String,
      type: FlowType.fromApi(json['type'] as String),
      status: TxStatus.fromApi(json['status'] as String),
      amount: json['amount'].toString(),
      occurredOn: DateTime.parse(json['occurred_on'] as String),
      category: category == null ? null : CategoryRef.fromJson(category as Map<String, dynamic>),
      description: json['description'] as String?,
      source: json['source'] as String?,
      paymentMethod: PaymentMethod.fromApi(json['payment_method'] as String?),
    );
  }
}

class TransactionPage {
  const TransactionPage({required this.items, required this.total, required this.limit, required this.offset});

  final List<Transaction> items;
  final int total;
  final int limit;
  final int offset;

  factory TransactionPage.fromJson(Map<String, dynamic> json) => TransactionPage(
        items: (json['items'] as List<dynamic>)
            .map((item) => Transaction.fromJson(item as Map<String, dynamic>))
            .toList(),
        total: json['total'] as int,
        limit: json['limit'] as int,
        offset: json['offset'] as int,
      );
}

/// Solde calculé PAR LE SERVEUR : solde de départ + revenus reçus - dépenses.
/// Les revenus attendus sont donnés à part et ne sont jamais comptés dans le solde.
class Balance {
  const Balance({
    required this.currency,
    required this.openingBalance,
    required this.incomeConfirmed,
    required this.expense,
    required this.balance,
    required this.incomeExpected,
    this.openingBalanceDate,
    this.debtFlow = '0',
  });

  final String currency;
  final String openingBalance;
  final DateTime? openingBalanceDate;
  final String incomeConfirmed;
  final String expense;
  final String balance;
  final String incomeExpected;

  /// Effet net des dettes et créances sur le solde (emprunté − prêté − remboursements versés + reçus).
  /// Ni un revenu ni une dépense : il n'apparaît pas dans les totaux du mois.
  final String debtFlow;

  bool get hasExpectedIncome => (double.tryParse(incomeExpected) ?? 0) > 0;

  factory Balance.fromJson(Map<String, dynamic> json) {
    final date = json['opening_balance_date'];
    return Balance(
      currency: json['currency'] as String,
      openingBalance: json['opening_balance'].toString(),
      openingBalanceDate: date == null ? null : DateTime.parse(date as String),
      incomeConfirmed: json['income_confirmed'].toString(),
      expense: json['expense'].toString(),
      balance: json['balance'].toString(),
      incomeExpected: json['income_expected'].toString(),
      debtFlow: json['debt_flow']?.toString() ?? '0',
    );
  }
}

enum PeriodPreset { all, month, week, custom }

/// Filtres de l'historique. Objet immuable : chaque changement crée un nouveau filtre,
/// ce qui déclenche automatiquement le rechargement de la liste.
class TransactionFilter {
  const TransactionFilter({
    this.type,
    this.categoryId,
    this.categoryName,
    this.preset = PeriodPreset.all,
    this.dateFrom,
    this.dateTo,
    this.query = '',
  });

  final FlowType? type;
  final String? categoryId;
  final String? categoryName;
  final PeriodPreset preset;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final String query;

  static const _keep = Object();

  bool get isActive =>
      type != null || categoryId != null || preset != PeriodPreset.all || query.trim().isNotEmpty;

  TransactionFilter _copy({
    Object? type = _keep,
    Object? categoryId = _keep,
    Object? categoryName = _keep,
    PeriodPreset? preset,
    Object? dateFrom = _keep,
    Object? dateTo = _keep,
    String? query,
  }) {
    return TransactionFilter(
      type: identical(type, _keep) ? this.type : type as FlowType?,
      categoryId: identical(categoryId, _keep) ? this.categoryId : categoryId as String?,
      categoryName: identical(categoryName, _keep) ? this.categoryName : categoryName as String?,
      preset: preset ?? this.preset,
      dateFrom: identical(dateFrom, _keep) ? this.dateFrom : dateFrom as DateTime?,
      dateTo: identical(dateTo, _keep) ? this.dateTo : dateTo as DateTime?,
      query: query ?? this.query,
    );
  }

  /// Changer de type efface la catégorie choisie (elle appartient à l'autre type).
  TransactionFilter withType(FlowType? value) => _copy(type: value, categoryId: null, categoryName: null);

  TransactionFilter withCategory(String? id, String? name) => _copy(categoryId: id, categoryName: name);

  TransactionFilter withQuery(String value) => _copy(query: value);

  TransactionFilter withPreset(PeriodPreset value, {DateTime? from, DateTime? to, DateTime? now}) {
    final base = now ?? DateTime.now();
    final day = DateTime(base.year, base.month, base.day);
    switch (value) {
      case PeriodPreset.all:
        return _copy(preset: value, dateFrom: null, dateTo: null);
      case PeriodPreset.month:
        // Jour 0 du mois suivant = dernier jour du mois courant.
        return _copy(
          preset: value,
          dateFrom: DateTime(day.year, day.month, 1),
          dateTo: DateTime(day.year, day.month + 1, 0),
        );
      case PeriodPreset.week:
        return _copy(preset: value, dateFrom: DateTime(day.year, day.month, day.day - 6), dateTo: day);
      case PeriodPreset.custom:
        return _copy(preset: value, dateFrom: from, dateTo: to);
    }
  }

  /// Paramètres de la requête GET /transactions.
  Map<String, dynamic> toQuery() => {
        if (type != null) 'type': type!.api,
        if (categoryId != null) 'category_id': categoryId,
        if (dateFrom != null) 'date_from': toIsoDate(dateFrom!),
        if (dateTo != null) 'date_to': toIsoDate(dateTo!),
        if (query.trim().isNotEmpty) 'q': query.trim(),
      };
}
