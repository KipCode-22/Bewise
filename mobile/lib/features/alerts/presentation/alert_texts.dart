import 'package:flutter/widgets.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/utils/formatters.dart';
import '../data/app_alert.dart';

/// Compose le message d'une alerte dans la langue de l'utilisateur, à partir des valeurs du serveur.
String alertBody(AppStrings t, AppAlert alert, String currency, Locale locale) {
  String money(String? value) => formatMoney(value, currency, locale);
  final name = alert.subjectName ?? '';
  final days = alert.days ?? 0;

  switch (alert.type) {
    case 'BUDGET_EXHAUSTED':
      return t.alertBudgetExhausted(money(alert.amount));
    case 'BUDGET_LOW':
      return t.alertBudgetLow(money(alert.amount), money(alert.factor('average_daily_expense')));
    case 'CHARGE_OVERDUE':
      return t.alertChargeOverdue(name, money(alert.amount), days);
    case 'CHARGE_DUE_SOON':
      return t.alertChargeDueSoon(name, money(alert.amount), days);
    case 'GOAL_OVERDUE':
      return t.alertGoalOverdue(name, money(alert.amount));
    case 'GOAL_AT_RISK':
      final progress = double.tryParse(alert.factor('progress') ?? '') ?? 0;
      return t.alertGoalAtRisk(name, days, formatPct(progress, locale));
    case 'DEBT_OVERDUE':
      return t.alertDebtOverdue(name, money(alert.amount), days);
    case 'DEBT_DUE_SOON':
      return t.alertDebtDueSoon(name, money(alert.amount), days);
    case 'RECEIVABLE_OVERDUE':
      return t.alertReceivableOverdue(name, money(alert.amount), days);
    case 'RECEIVABLE_DUE_SOON':
      return t.alertReceivableDueSoon(name, money(alert.amount), days);
    default:
      return ''; // type inconnu (serveur plus récent que l'application) : le titre générique suffit
  }
}

/// Met en forme la valeur d'un facteur selon son genre (montant, nombre, date, pourcentage).
String factorValue(AlertFactor factor, String currency, Locale locale) {
  switch (factor.kind) {
    case 'money':
      return formatMoney(factor.value, currency, locale);
    case 'date':
      final date = DateTime.tryParse(factor.value);
      return date == null ? factor.value : formatDate(date, locale);
    case 'percent':
      return formatPct(double.tryParse(factor.value) ?? 0, locale);
    default:
      return factor.value;
  }
}
