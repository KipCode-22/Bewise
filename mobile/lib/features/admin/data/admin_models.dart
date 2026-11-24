/// Données de l'espace d'administration (cahier §7). Rien de financier : des comptes, des nombres, le journal.
library;

DateTime? _dateTime(Object? value) => value == null ? null : DateTime.parse(value as String).toLocal();

class AdminStats {
  const AdminStats({
    required this.usersTotal,
    required this.usersActive,
    required this.usersSuspended,
    required this.admins,
    required this.newUsers30d,
    required this.activeUsers30d,
    required this.onboardingCompleted,
    required this.transactionsTotal,
    required this.transactions30d,
    required this.goalsActive,
    required this.debtsOpen,
    required this.recurringActive,
    required this.signupsByMonth,
  });

  final int usersTotal;
  final int usersActive;
  final int usersSuspended;
  final int admins;
  final int newUsers30d;
  final int activeUsers30d;
  final int onboardingCompleted;
  final int transactionsTotal;
  final int transactions30d;
  final int goalsActive;
  final int debtsOpen;
  final int recurringActive;
  final List<(String, int)> signupsByMonth; // ("2026-11", 12)

  factory AdminStats.fromJson(Map<String, dynamic> json) => AdminStats(
        usersTotal: json['users_total'] as int,
        usersActive: json['users_active'] as int,
        usersSuspended: json['users_suspended'] as int,
        admins: json['admins'] as int,
        newUsers30d: json['new_users_30d'] as int,
        activeUsers30d: json['active_users_30d'] as int,
        onboardingCompleted: json['onboarding_completed'] as int,
        transactionsTotal: json['transactions_total'] as int,
        transactions30d: json['transactions_30d'] as int,
        goalsActive: json['goals_active'] as int,
        debtsOpen: json['debts_open'] as int,
        recurringActive: json['recurring_active'] as int,
        signupsByMonth: (json['signups_by_month'] as List<dynamic>)
            .map((item) => ((item as Map<String, dynamic>)['month'] as String, item['count'] as int))
            .toList(),
      );
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.email,
    required this.role,
    required this.isActive,
    required this.createdAt,
    this.lastLoginAt,
  });

  final String id;
  final String email;
  final String role; // USER | ADMIN
  final bool isActive;
  final DateTime createdAt;
  final DateTime? lastLoginAt;

  bool get isAdmin => role == 'ADMIN';

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
        id: json['id'] as String,
        email: json['email'] as String,
        role: json['role'] as String,
        isActive: json['is_active'] as bool,
        createdAt: _dateTime(json['created_at'])!,
        lastLoginAt: _dateTime(json['last_login_at']),
      );
}

class SupportInfo {
  const SupportInfo({
    required this.user,
    required this.onboardingCompleted,
    required this.transactions,
    required this.goals,
    required this.debts,
    required this.recurringCharges,
    this.situation,
    this.language,
    this.currency,
    this.firstActivity,
    this.lastActivity,
  });

  final AdminUser user;
  final String? situation;
  final String? language;
  final String? currency;
  final bool onboardingCompleted;
  final int transactions;
  final int goals;
  final int debts;
  final int recurringCharges;
  final DateTime? firstActivity;
  final DateTime? lastActivity;

  factory SupportInfo.fromJson(Map<String, dynamic> json) {
    final counts = json['counts'] as Map<String, dynamic>;
    DateTime? day(Object? value) => value == null ? null : DateTime.parse(value as String);
    return SupportInfo(
      user: AdminUser.fromJson(json['user'] as Map<String, dynamic>),
      situation: json['situation'] as String?,
      language: json['language'] as String?,
      currency: json['currency'] as String?,
      onboardingCompleted: json['onboarding_completed'] as bool,
      transactions: counts['transactions'] as int,
      goals: counts['goals'] as int,
      debts: counts['debts'] as int,
      recurringCharges: counts['recurring_charges'] as int,
      firstActivity: day(json['first_activity']),
      lastActivity: day(json['last_activity']),
    );
  }
}

class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.createdAt,
    this.actorEmail,
    this.targetEmail,
    this.details,
    this.ipAddress,
  });

  final String id;
  final String action;
  final String? actorEmail;
  final String? targetEmail;
  final Map<String, dynamic>? details;
  final String? ipAddress;
  final DateTime createdAt;

  factory AuditEntry.fromJson(Map<String, dynamic> json) => AuditEntry(
        id: json['id'] as String,
        action: json['action'] as String,
        actorEmail: json['actor_email'] as String?,
        targetEmail: json['target_email'] as String?,
        details: json['details'] as Map<String, dynamic>?,
        ipAddress: json['ip_address'] as String?,
        createdAt: _dateTime(json['created_at'])!,
      );
}

class AppSettingItem {
  const AppSettingItem({required this.key, required this.kind, required this.value, required this.defaultValue, this.minimum, this.maximum});

  final String key;
  final String kind; // int | bool | currency | language
  final Object? value;
  final Object? defaultValue;
  final int? minimum;
  final int? maximum;

  factory AppSettingItem.fromJson(Map<String, dynamic> json) => AppSettingItem(
        key: json['key'] as String,
        kind: json['kind'] as String,
        value: json['value'],
        defaultValue: json['default'],
        minimum: json['minimum'] as int?,
        maximum: json['maximum'] as int?,
      );
}
