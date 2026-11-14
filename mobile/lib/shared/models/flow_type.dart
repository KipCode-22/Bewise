/// Sens d'un montant : dépense ou revenu (mêmes valeurs que l'API).
enum FlowType {
  expense('EXPENSE'),
  income('INCOME');

  const FlowType(this.api);

  final String api;

  static FlowType fromApi(String value) =>
      FlowType.values.firstWhere((type) => type.api == value, orElse: () => FlowType.expense);
}
