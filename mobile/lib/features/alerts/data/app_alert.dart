enum AlertSeverity {
  high('HIGH'),
  medium('MEDIUM');

  const AlertSeverity(this.api);

  final String api;

  static AlertSeverity fromApi(String value) =>
      AlertSeverity.values.firstWhere((s) => s.api == value, orElse: () => AlertSeverity.medium);
}

/// Un chiffre qui a déclenché l'alerte : l'utilisateur peut voir pourquoi on le prévient.
class AlertFactor {
  const AlertFactor({required this.code, required this.value, required this.kind});

  final String code;

  /// Texte brut ("2500.00", "2026-11-20", "25.0") : l'application le met en forme selon `kind`.
  final String value;

  /// money | number | date | percent
  final String kind;

  factory AlertFactor.fromJson(Map<String, dynamic> json) => AlertFactor(
        code: json['code'] as String,
        value: json['value'].toString(),
        kind: json['kind'] as String,
      );
}

/// Une alerte. Le serveur n'envoie AUCUN texte : seulement un type et des valeurs. Le message est composé ici,
/// dans la langue de l'utilisateur, et un type inconnu (version plus récente du serveur) reste affichable.
class AppAlert {
  const AppAlert({
    required this.key,
    required this.type,
    required this.severity,
    required this.factors,
    this.subjectId,
    this.subjectName,
    this.amount,
    this.days,
    this.date,
  });

  /// Clé stable : sert à masquer l'alerte, et la fait réapparaître quand la situation change.
  final String key;
  final String type;
  final AlertSeverity severity;
  final String? subjectId;
  final String? subjectName;
  final String? amount;
  final int? days;
  final DateTime? date;
  final List<AlertFactor> factors;

  String? factor(String code) {
    for (final factor in factors) {
      if (factor.code == code) return factor.value;
    }
    return null;
  }

  factory AppAlert.fromJson(Map<String, dynamic> json) {
    final date = json['date'];
    return AppAlert(
      key: json['key'] as String,
      type: json['type'] as String,
      severity: AlertSeverity.fromApi(json['severity'] as String),
      subjectId: json['subject_id'] as String?,
      subjectName: json['subject_name'] as String?,
      amount: json['amount']?.toString(),
      days: json['days'] as int?,
      date: date == null ? null : DateTime.parse(date as String),
      factors: ((json['factors'] as List<dynamic>?) ?? const [])
          .map((item) => AlertFactor.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}
