import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../goals/application/goals_providers.dart';
import '../../goals/presentation/goal_form_screen.dart';
import '../../profile/presentation/income_questions.dart';
import '../application/income_providers.dart';
import '../data/income_insights.dart';

const _tabular = [FontFeature.tabularFigures()];

BoxDecoration _card(ColorScheme scheme) => BoxDecoration(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: scheme.outline),
    );

/// Plus > Mes revenus (cahier §3.2, §5.5, §5.6) : réponses aux questions de revenus, rythme des entrées d'argent,
/// revenu de référence prudent, dépenses essentielles par priorité, réserve de sécurité et plan des objectifs.
class IncomeScreen extends ConsumerWidget {
  const IncomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(incomeInsightsProvider);
    final data = async.value;

    Widget content;
    if (data == null) {
      content = async.hasError
          ? Column(
              children: [
                Text(t.incomeError, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => ref.invalidate(incomeInsightsProvider), child: Text(t.retry)),
              ],
            )
          : const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
    } else {
      content = _IncomeBody(data: data);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.myIncome, style: theme.textTheme.titleLarge),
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
                ref.invalidate(incomeInsightsProvider);
                try {
                  await ref.read(incomeInsightsProvider.future);
                } catch (_) {}
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  Text(t.incomeIntro, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 16),
                  content,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children, this.title, this.color});

  final String? title;
  final List<Widget> children;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: color == null
          ? _card(scheme)
          : BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[Text(title!, style: theme.textTheme.titleSmall), const SizedBox(height: 8)],
          ...children,
        ],
      ),
    );
  }
}

class _IncomeBody extends ConsumerWidget {
  const _IncomeBody({required this.data});

  final IncomeInsights data;

  Future<void> _accept(BuildContext context, WidgetRef ref, GoalProposal proposal) async {
    final t = AppStrings.of(context);
    try {
      // L'accord de l'utilisateur (cahier §5.6) : c'est ce geste, et lui seul, qui modifie l'objectif.
      await ref.read(goalActionsProvider).update(proposal.goalId, {'deadline': toIsoDate(proposal.proposedDeadline)});
      ref.invalidate(incomeInsightsProvider);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.proposalAccepted)));
    } on ApiException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.goalError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    String money(String? value) => formatMoney(value, data.currency, locale);
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    final answers = <String>[
      if (data.incomeFrequency != null) t.incomeFrequencyLabel(data.incomeFrequency!),
      if (data.usualIncome != null) t.perMonthAmount(money(data.usualIncome)),
      if (data.payday != null) t.paydayValue(data.payday!),
      ...data.incomeSources.map(t.incomeSourceLabel),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Card(
          title: t.incomeAnswersTitle,
          children: [
            Text(answers.isEmpty ? t.notSet : answers.join(' · '), style: theme.textTheme.bodyMedium),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => showIncomeQuestionsSheet(context), child: Text(t.edit)),
            ),
          ],
        ),
        if (data.lowIncomePeriod)
          _Card(
            color: scheme.secondaryContainer,
            title: t.lowIncomeTitle,
            children: [Text(t.lowIncomeBody, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSecondaryContainer))],
          ),
        if (data.reference == null)
          _Card(children: [Text(t.incomeHistoryShort, style: theme.textTheme.bodyLarge)])
        else ...[
          _Card(
            title: t.referenceIncomeTitle,
            children: [
              if (data.regularity != null)
                Text(t.regularityLabel(data.regularity!), style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary)),
              Text(
                t.perMonthAmount(money(data.reference)),
                style: theme.textTheme.headlineSmall?.copyWith(fontFeatures: _tabular),
              ),
              const SizedBox(height: 4),
              Text(data.referenceFromDeclared ? t.referenceFromDeclared : t.referenceIncomeExplain, style: muted),
              if (data.average != null) ...[
                const SizedBox(height: 6),
                Text(t.incomeAverageLine(money(data.average), money(data.lowest), money(data.highest)), style: theme.textTheme.bodyMedium),
              ],
              if (data.entriesPerMonth != null)
                Text(t.incomeEntriesLine(data.entriesPerMonth!.replaceAll('.', locale.languageCode == 'fr' ? ',' : '.')), style: muted),
              if (data.referenceDailyBudget != null) ...[
                const SizedBox(height: 6),
                Text(t.referenceDailyLine(money(data.referenceDailyBudget)), style: theme.textTheme.bodyMedium),
              ],
            ],
          ),
        ],
        if (data.essentials.isNotEmpty)
          _Card(
            title: t.essentialsTitle,
            children: [
              for (final item in data.essentials)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        item.covered ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
                        size: 20,
                        color: item.covered ? scheme.primary : scheme.error,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(t.categoryName(item.code, item.label), style: theme.textTheme.bodyLarge),
                            Text(
                              '${t.essentialKind(item.kind)} · ${item.covered ? t.essentialCovered : t.essentialNotCovered}',
                              style: muted?.copyWith(color: item.covered ? null : scheme.error),
                            ),
                          ],
                        ),
                      ),
                      Text(money(item.monthly), style: theme.textTheme.bodyMedium?.copyWith(fontFeatures: _tabular)),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Text(t.essentialTotal(money(data.essentialMonthly)), style: theme.textTheme.titleSmall),
            ],
          ),
        if (data.reserve != null)
          _Card(
            title: t.reserveTitle,
            children: [
              Text(t.reserveTarget(money(data.reserve!.target), data.reserve!.months), style: theme.textTheme.bodyMedium),
              Text(t.reserveCurrent(money(data.reserve!.current)), style: muted),
              const SizedBox(height: 6),
              Text(
                data.reserve!.hasSuggestion ? t.reserveSuggest(money(data.reserve!.surplusLastMonth)) : t.reserveNoSurplus,
                style: theme.textTheme.bodyMedium,
              ),
              if (data.reserve!.goalId == null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => context.push(
                      Routes.goalNew,
                      extra: GoalDraft(name: t.reserveGoalName, target: data.reserve!.target),
                    ),
                    icon: const Icon(Icons.shield_outlined),
                    label: Text(t.createReserve),
                  ),
                ),
            ],
          ),
        if (data.goalPlan != null && data.goalPlan!.hasGoals)
          _Card(
            title: t.goalPlanTitle,
            children: [
              Text(
                data.goalPlan!.fits
                    ? t.goalPlanFits(money(data.goalPlan!.capacity), money(data.goalPlan!.required))
                    : t.goalPlanShort(money(data.goalPlan!.capacity), money(data.goalPlan!.required)),
                style: theme.textTheme.bodyMedium,
              ),
              for (final proposal in data.goalPlan!.proposals) ...[
                const SizedBox(height: 8),
                Text(
                  t.goalProposalLine(
                    proposal.name,
                    proposal.currentDeadline == null ? '—' : formatDate(proposal.currentDeadline!, locale),
                    formatDate(proposal.proposedDeadline, locale),
                    money(proposal.proposedMonthly),
                  ),
                  style: theme.textTheme.bodyMedium,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonal(onPressed: () => _accept(context, ref, proposal), child: Text(t.acceptProposal)),
                ),
              ],
              const SizedBox(height: 6),
              Text(t.goalPlanConsent, style: muted),
            ],
          ),
        Text(t.forecastHypothesesTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        for (final h in data.hypotheses)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('• ${t.incomeHypothesis(h.code, h.kind == 'money' ? money(h.value) : (h.value ?? ''))}', style: muted),
          ),
      ],
    );
  }
}
