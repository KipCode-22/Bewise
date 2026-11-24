import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/category_icon.dart';
import '../../debts/presentation/debt_form_screen.dart';
import '../../goals/presentation/goal_form_screen.dart';
import '../../transactions/presentation/transaction_form_screen.dart';
import '../data/simulation.dart';

const _tabular = [FontFeature.tabularFigures()];

BoxDecoration _card(ColorScheme scheme) => BoxDecoration(
  color: scheme.surface,
  borderRadius: BorderRadius.circular(20),
  border: Border.all(color: scheme.outline),
);

/// Couleur d'une appréciation : vert confortable, jaune serré ou à prévoir, rouge difficile ou impossible.
Color assessmentColor(BuildContext context, Assessment assessment) {
  final scheme = Theme.of(context).colorScheme;
  return switch (assessment) {
    Assessment.comfortable => flowColor(context, FlowType.income),
    Assessment.tight => scheme.onSecondaryContainer,
    Assessment.toPlan => scheme.primary,
    Assessment.difficult || Assessment.impossible => scheme.error,
  };
}

/// Valeur d'un facteur ou d'une hypothèse, mise en forme selon son genre.
String simValue(SimFactor factor, String currency, Locale locale) {
  final value = factor.value ?? '';
  switch (factor.kind) {
    case 'money':
      return formatMoney(value, currency, locale);
    case 'date':
      final date = DateTime.tryParse(value);
      return date == null ? value : formatDate(date, locale);
    default:
      return value;
  }
}

/// Résultat de « Et si j'achète ? ». Tout vient du serveur ; l'application compose les phrases.
class PurchaseResultView extends StatelessWidget {
  const PurchaseResultView({super.key, required this.result});

  final PurchaseSimulation result;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = result.currency;
    String money(String? value) => formatMoney(value, currency, locale);
    final horizon = formatDate(result.horizon, locale);
    final installments = result.options.where((o) => o.kind == PayKind.installments).toList();
    final createGoal = result.suggestions.where((s) => s.code == 'CREATE_GOAL').firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('${result.name} · ${money(result.amount)}', style: theme.textTheme.titleMedium)),
            if (result.essential)
              Text(
                t.essentialBadge,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.simBaselineTitle, style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSecondaryContainer)),
              const SizedBox(height: 6),
              for (final line in [
                t.simBaselineLine(money(result.baseline.perDay), horizon),
                t.budgetAvailable(money(result.baseline.available)),
                t.simProjectedLine(money(result.baseline.projectedBalance), horizon),
              ])
                Text(line, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSecondaryContainer)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (final option in result.options) ...[
          _OptionCard(option: option, currency: currency),
          const SizedBox(height: 14),
        ],
        if (result.suggestions.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _card(scheme),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.simSuggestionsTitle, style: theme.textTheme.titleSmall),
                const SizedBox(height: 6),
                for (final suggestion in result.suggestions)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.lightbulb_outline_rounded, size: 18, color: scheme.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _suggestionText(t, suggestion, currency, locale),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        // Transformer la simulation en action réelle : un formulaire pré-rempli, que l'utilisateur valide lui-même.
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(t.simRecordExpense),
              onPressed: () => context.push(
                Routes.transactionNew,
                extra: TransactionDraft(
                  type: FlowType.expense,
                  amount: result.amount,
                  description: result.name,
                  category: result.category,
                ),
              ),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.savings_outlined),
              label: Text(t.simCreateGoal),
              onPressed: () => context.push(
                Routes.goalNew,
                extra: GoalDraft(name: result.name, target: result.amount, deadline: createGoal?.date),
              ),
            ),
            if (installments.isNotEmpty)
              OutlinedButton.icon(
                icon: const Icon(Icons.handshake_outlined),
                label: Text(t.simRecordDebt),
                onPressed: () {
                  final option = installments.first;
                  context.push(
                    Routes.debtNew,
                    extra: DebtFormArgs(
                      note: result.name,
                      principal: result.amount,
                      installments: option.count,
                      frequency: option.frequency,
                      rate: option.interestRatePct,
                      firstDue: option.immediate.purchaseDate,
                    ),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(t.simHypothesesTitle, style: theme.textTheme.titleSmall),
            children: [
              for (final h in result.hypotheses)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '• ${t.hypothesisText(h.code, simValue(h, currency, locale))}',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Text(t.simDecisionNote, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
      ],
    );
  }

  String _suggestionText(AppStrings t, SimSuggestion s, String currency, Locale locale) {
    String money(String? value) => formatMoney(value, currency, locale);
    final date = s.date == null ? '' : formatDate(s.date!, locale);
    return switch (s.code) {
      'DEFER' => t.suggestionDefer(date),
      'SPREAD' => t.suggestionSpread(s.count ?? 0, money(s.amount)),
      'USE_GOAL' => t.suggestionUseGoal(s.goalName ?? '', money(s.amount)),
      'CREATE_GOAL' => t.suggestionCreateGoal(money(s.weekly), money(s.monthly), date),
      _ => '',
    };
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({required this.option, required this.currency});

  final OptionResult option;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    String money(String? value) => formatMoney(value, currency, locale);
    final rate = option.interestRatePct == null
        ? null
        : formatPct(double.tryParse(option.interestRatePct!) ?? 0, locale);

    final costLines = <String>[
      if (option.kind == PayKind.installments) ...[
        if (option.installmentAmount != null) t.simInstallment(money(option.installmentAmount), option.frequency),
        t.simTotalCost(money(option.totalCost)),
        if (option.hasInterest) t.simInterest(money(option.interest)),
      ],
      if (option.kind == PayKind.goal)
        t.simGoalUsed(money(option.goalUsed), formatPct(option.goalProgressAfter ?? 0, locale)),
    ];

    // Material (et non un simple Container coloré) : les « Pourquoi ? » dépliables y dessinent leur effet de toucher.
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.payOptionTitle(option.kind.api, option.count, rate, option.goalName),
              style: theme.textTheme.titleMedium,
            ),
            for (final line in costLines)
              Text(line, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            _ScenarioBlock(title: t.simNow, scenario: option.immediate, currency: currency),
            Divider(height: 24, color: scheme.outline),
            _ScenarioBlock(
              title: t.simOn(formatDate(option.deferred.purchaseDate, locale)),
              scenario: option.deferred,
              currency: currency,
            ),
          ],
        ),
      ),
    );
  }
}

class _ScenarioBlock extends StatelessWidget {
  const _ScenarioBlock({required this.title, required this.scenario, required this.currency});

  final String title;
  final Scenario scenario;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    String money(String? value) => formatMoney(value, currency, locale);
    final color = assessmentColor(context, scenario.assessment);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: Text(
                t.assessmentLabel(scenario.assessment.api),
                style: theme.textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(t.assessmentExplain(scenario.assessment.api), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 4),
        Text(
          t.simPerDayAfter(money(scenario.perDayAfter)),
          style: theme.textTheme.bodyLarge?.copyWith(fontFeatures: _tabular),
        ),
        Text(t.simAvailableAfter(money(scenario.availableAfter)), style: theme.textTheme.bodySmall),
        if (scenario.hasLaterPayment && scenario.preparePerDay != null && scenario.firstPaymentAfter != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${t.simPrepare(money(scenario.preparePerDay), formatDate(scenario.firstPaymentAfter!, locale))} '
              '${t.simPerDayIfPreparing(money(scenario.perDayIfPreparing))}',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        for (final goal in scenario.brokenGoals)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              t.simGoalBroken(goal.name, money(goal.effortBeforeHorizon)),
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
        Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            dense: true,
            title: Text(t.simWhy, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.primary)),
            children: [
              for (final factor in scenario.factors)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.simFactorLabel(factor.code),
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      Text(
                        simValue(factor, currency, locale),
                        style: theme.textTheme.bodySmall?.copyWith(fontFeatures: _tabular),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
