import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../dashboard/application/dashboard_providers.dart';
import '../../dashboard/data/dashboard.dart';
import '../../dashboard/presentation/dashboard_section.dart';

/// Onglet Budget : le budget du jour en détail, avec ce qui entre (ou pas encore) dans le calcul.
/// Charges récurrentes, échéances de dettes et objectifs d'épargne y sont détaillés.
class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(currentDashboardProvider);
    final data = async.value;

    Widget content;
    if (data == null) {
      content = async.hasError
          ? Column(
              children: [
                Text(
                  t.dashboardError,
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => ref.invalidate(currentDashboardProvider), child: Text(t.retry)),
              ],
            )
          : const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BudgetCard(budget: data.budget, currency: data.currency),
          const SizedBox(height: 16),
          _HowItWorks(data: data),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.go(Routes.moreRecurring),
            icon: const Icon(Icons.event_repeat_outlined),
            label: Text(t.manageCharges),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.go(Routes.moreDebts),
            icon: const Icon(Icons.handshake_outlined),
            label: Text(t.manageDebts),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.go(Routes.moreGoals),
            icon: const Icon(Icons.savings_outlined),
            label: Text(t.manageGoals),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.push(Routes.alerts),
            icon: const Icon(Icons.notifications_outlined),
            label: Text(t.viewAlerts),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.tabBudget, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(currentDashboardProvider);
                try {
                  await ref.read(currentDashboardProvider.future);
                } catch (_) {}
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [content],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Détail du calcul : l'utilisateur voit d'où vient le chiffre qu'on lui recommande.
class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.data});

  final Dashboard data;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final budget = data.budget;
    final currency = data.currency;

    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
              Text(
                value,
                style: theme.textTheme.titleSmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.budgetHowTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          row(t.currentBalance, formatMoney(data.balance.balance, currency, locale)),
          row(
            t.budgetCharges,
            budget.chargesIncluded ? formatMoney(budget.chargesDue, currency, locale) : t.notYetManaged,
          ),
          if (budget.chargesIncluded && budget.chargesUntil != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                t.budgetUntil(formatDate(budget.chargesUntil!, locale)),
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          if (budget.debtsIncluded) row(t.budgetDebts, formatMoney(budget.debtsDue, currency, locale)),
          row(
            t.budgetReserved,
            budget.reservedIncluded ? formatMoney(budget.reserved, currency, locale) : t.notYetManaged,
          ),
          Divider(height: 20, color: scheme.outline),
          row(t.budgetAvailableRow, formatMoney(budget.available, currency, locale)),
          row(t.budgetDaysRow, budget.daysLeft?.toString() ?? '—'),
          row(t.budgetPerDayRow, budget.perDay == null ? '—' : formatMoney(budget.perDay, currency, locale)),
          const SizedBox(height: 10),
          Text(
            t.budgetFormula,
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
