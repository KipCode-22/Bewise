import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/category_icon.dart';
import '../../recurring/data/recurring_charge.dart';
import '../../recurring/presentation/recurring_charge_form_screen.dart';
import '../application/analysis_providers.dart';
import '../data/analysis.dart';

const _tabular = [FontFeature.tabularFigures()];

BoxDecoration _card(ColorScheme scheme) => BoxDecoration(
  color: scheme.surface,
  borderRadius: BorderRadius.circular(20),
  border: Border.all(color: scheme.outline),
);

/// Plus > Mes habitudes (cahier §5.3, §4.2) : des constats compréhensibles et non culpabilisants.
class AnalysisScreen extends ConsumerWidget {
  const AnalysisScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(analysisProvider);
    final data = async.value;

    Widget content;
    if (data == null) {
      content = async.hasError
          ? Column(
              children: [
                Text(t.analysisError, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => ref.invalidate(analysisProvider), child: Text(t.retry)),
              ],
            )
          : const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            );
    } else if (!data.sufficientHistory) {
      content = Container(
        padding: const EdgeInsets.all(20),
        decoration: _card(scheme),
        child: Text(t.analysisHistoryShort(data.historyDays), style: theme.textTheme.bodyLarge),
      );
    } else {
      content = _AnalysisBody(data: data);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.analysisTitle, style: theme.textTheme.titleLarge),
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
                ref.invalidate(analysisProvider);
                try {
                  await ref.read(analysisProvider.future);
                } catch (_) {}
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  Text(t.analysisIntro, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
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

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.note});

  final String title;
  final String? note;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: _card(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          if (note != null) ...[
            const SizedBox(height: 4),
            Text(note!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _AnalysisBody extends StatelessWidget {
  const _AnalysisBody({required this.data});

  final Analysis data;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = data.currency;
    String money(String? value) => formatMoney(value, currency, locale);
    String category(AnalysisCategory c) => t.categoryName(c.code, c.name ?? t.noCategory);
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final averages = data.averages!;
    final expenseColor = flowColor(context, FlowType.expense);
    final incomeColor = flowColor(context, FlowType.income);
    final maxBlock = data.evolution.fold<double>(
      0,
      (m, b) => math.max(m, math.max(double.tryParse(b.expense) ?? 0, double.tryParse(b.income) ?? 0)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t.analysisPeriod(data.windowDays, money(data.totalSpent)), style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        _Section(
          title: t.averagesTitle,
          children: [
            Row(
              children: [
                for (final (value, label) in [
                  (averages.daily, t.perDayShort),
                  (averages.weekly, t.perWeekShort),
                  (averages.monthly, t.perMonthShort),
                ])
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(money(value), style: theme.textTheme.titleSmall?.copyWith(fontFeatures: _tabular)),
                        Text(label, style: muted),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
        _Section(
          title: t.topCategoriesTitle,
          children: [
            for (final c in data.topCategories)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(category(c.category), style: theme.textTheme.bodyLarge)),
                        Text(formatPct(c.sharePct, locale), style: theme.textTheme.bodyMedium),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (c.sharePct / 100).clamp(0, 1).toDouble(),
                        minHeight: 6,
                        backgroundColor: scheme.outline,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(t.perMonthAmount(money(c.monthly)), style: muted),
                  ],
                ),
              ),
          ],
        ),
        if (data.evolution.length >= 2)
          _Section(
            title: t.evolutionTitle,
            note: data.expenseChangePct == null
                ? null
                : t.evolutionChange(formatPct(data.expenseChangePct!, locale, signed: true)),
            children: [
              for (final block in data.evolution)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 92,
                        child: Text(formatDate(block.dateTo, locale), style: muted, overflow: TextOverflow.ellipsis),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final (value, color) in [(block.income, incomeColor), (block.expense, expenseColor)])
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 1),
                                child: FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: maxBlock <= 0
                                      ? 0.0
                                      : math.max(((double.tryParse(value) ?? 0) / maxBlock), 0.01),
                                  child: Container(
                                    height: 6,
                                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 12,
                children: [
                  Text('■ ${t.filterIncomes}', style: muted?.copyWith(color: incomeColor)),
                  Text('■ ${t.filterExpenses}', style: muted?.copyWith(color: expenseColor)),
                ],
              ),
            ],
          ),
        if (data.recurringPatterns.isNotEmpty)
          _Section(
            title: t.recurringPatternsTitle,
            note: t.recurringPatternsBody,
            children: [
              for (final p in data.recurringPatterns)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  // En colonne : sur un petit écran, le bouton passe sous le texte au lieu de déborder.
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.label, style: theme.textTheme.bodyLarge),
                      Text(t.patternLine(money(p.typicalAmount), p.frequency, p.count), style: muted),
                      TextButton(
                        onPressed: () => context.push(
                          Routes.recurringNew,
                          extra: ChargeDraft(
                            name: p.label,
                            amount: p.typicalAmount,
                            frequency: ChargeFrequency.fromApi(p.frequency),
                            category: p.category.ref,
                            nextDueDate: p.frequency == 'WEEKLY'
                                ? p.lastDate.add(const Duration(days: 7))
                                : DateTime(p.lastDate.year, p.lastDate.month + 1, p.lastDate.day),
                          ),
                        ),
                        child: Text(t.declareAsCharge),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        if (data.smallPurchases.isNotEmpty)
          _Section(
            title: t.smallPurchasesTitle,
            note: t.smallThresholdNote(money(data.smallPurchases.first.threshold)),
            children: [
              for (final s in data.smallPurchases)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(category(s.category), style: theme.textTheme.bodyLarge),
                      Text(
                        t.smallPurchasesLine(s.perMonth, money(s.typicalAmount), money(s.monthlyTotal)),
                        style: muted,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        if (data.unusualExpenses.isNotEmpty)
          _Section(
            title: t.unusualTitle,
            note: t.unusualNote,
            children: [
              for (final u in data.unusualExpenses)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(u.description ?? category(u.category), style: theme.textTheme.bodyLarge),
                      Text(
                        t.unusualLine(
                          money(u.amount),
                          formatDate(u.day, locale),
                          u.times.toStringAsFixed(1).replaceAll('.', locale.languageCode == 'fr' ? ',' : '.'),
                          money(u.usualAmount),
                        ),
                        style: muted,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        _Section(
          title: t.opportunitiesTitle,
          note: t.opportunitiesNote,
          children: [
            if (data.savingOpportunities.isEmpty)
              Text(t.opportunitiesNone, style: theme.textTheme.bodyMedium)
            else
              for (final o in data.savingOpportunities)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(category(o.category), style: theme.textTheme.bodyLarge),
                      Text(t.opportunityLine(o.reductionPct, money(o.estimatedSaving), money(o.monthly)), style: muted),
                    ],
                  ),
                ),
          ],
        ),
        Text(t.forecastHypothesesTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        for (final h in data.hypotheses)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '• ${t.analysisHypothesis(h.code, h.kind == 'money' ? money(h.value) : (h.value ?? ''))}',
              style: muted,
            ),
          ),
      ],
    );
  }
}
