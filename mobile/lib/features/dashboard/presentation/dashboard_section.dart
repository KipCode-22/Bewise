import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/category_icon.dart';
import '../../debts/presentation/debts_summary_card.dart';
import '../../profile/application/profile_controller.dart';
import '../application/dashboard_providers.dart';
import '../data/dashboard.dart';

const _tabular = [FontFeature.tabularFigures()];

String _capitalize(String text) => text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// "2026-10" -> "octobre 2026" (dans la langue de l'application).
String _monthLabel(BuildContext context, String key) {
  final parts = key.split('-');
  final date = DateTime(int.parse(parts[0]), int.parse(parts[1]));
  return MaterialLocalizations.of(context).formatMonthYear(date);
}

BoxDecoration _cardDecoration(ColorScheme scheme) => BoxDecoration(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: scheme.outline),
    );

/// Synthèse du mois : budget du jour, totaux, répartition par catégorie, évolution jour après jour.
/// Tout vient du serveur ; l'application ne fait aucun calcul d'argent.
class DashboardSection extends ConsumerWidget {
  const DashboardSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final month = ref.watch(dashboardMonthProvider);
    final controller = ref.read(dashboardMonthProvider.notifier);
    final isCurrent = controller.isCurrent;
    final async = ref.watch(dashboardProvider);
    final data = async.value;
    final monthLabel = _capitalize(MaterialLocalizations.of(context).formatMonthYear(month));

    Widget content;
    if (data == null) {
      content = async.hasError
          ? Column(
              children: [
                Text(
                  t.dashboardError,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => ref.invalidate(dashboardProvider), child: Text(t.retry)),
              ],
            )
          : const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MonthCard(data: data),
          const SizedBox(height: 14),
          _CategoriesCard(categories: data.categories, currency: data.currency),
          const SizedBox(height: 14),
          _DailyCard(points: data.daily),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data != null && isCurrent) ...[
          BudgetCard(budget: data.budget, currency: data.currency),
          const SizedBox(height: 14),
          if (!data.debts.isEmpty) ...[
            DebtsSummaryCard(summary: data.debts, currency: data.currency),
            const SizedBox(height: 14),
          ],
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            IconButton(
              tooltip: t.previousMonth,
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: controller.previous,
            ),
            Expanded(
              child: Text(monthLabel, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
            ),
            IconButton(
              tooltip: t.nextMonth,
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: isCurrent ? null : controller.next,
            ),
          ],
        ),
        const SizedBox(height: 8),
        content,
      ],
    );
  }
}

/// Budget du jour (estimation). Réutilisée par l'accueil et par l'onglet Budget.
class BudgetCard extends ConsumerWidget {
  const BudgetCard({super.key, required this.budget, required this.currency});

  final BudgetEstimate budget;
  final String currency;

  Future<void> _pickIncomeDate(BuildContext context, WidgetRef ref) async {
    final t = AppStrings.of(context);
    final start = today();
    final picked = await showDatePicker(
      context: context,
      initialDate: start.add(const Duration(days: 7)),
      firstDate: start,
      lastDate: start.add(const Duration(days: 400)),
    );
    if (picked == null || !context.mounted) return;
    try {
      await ref.read(profileControllerProvider.notifier).save({'next_income_date': toIsoDate(picked)});
      if (context.mounted) {
        ref.invalidate(dashboardProvider);
        ref.invalidate(currentDashboardProvider);
      }
    } on ApiException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.errGeneric)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final onCard = scheme.onSecondaryContainer;

    Widget body;
    switch (budget.status) {
      case BudgetStatus.ok:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              formatMoney(budget.perDay, currency, locale),
              style: theme.textTheme.headlineMedium?.copyWith(color: onCard, fontFeatures: _tabular),
            ),
            Text(t.perDayLabel, style: theme.textTheme.bodyMedium?.copyWith(color: onCard)),
            const SizedBox(height: 10),
            Text(
              t.budgetDays(budget.daysLeft ?? 1),
              style: theme.textTheme.bodyMedium?.copyWith(color: onCard),
            ),
            Text(
              t.budgetAvailable(formatMoney(budget.available, currency, locale)),
              style: theme.textTheme.bodyMedium?.copyWith(color: onCard),
            ),
            if (asDouble(budget.chargesDue) > 0 && budget.chargesUntil != null)
              Text(
                t.budgetChargesLine(
                  formatMoney(budget.chargesDue, currency, locale),
                  formatDate(budget.chargesUntil!, locale),
                ),
                style: theme.textTheme.bodyMedium?.copyWith(color: onCard),
              ),
            if (budget.nextIncomeFromPayday)
              Text(t.budgetFromPayday, style: theme.textTheme.bodySmall?.copyWith(color: onCard)),
            if (asDouble(budget.debtsDue) > 0)
              Text(
                t.budgetDebtsLine(formatMoney(budget.debtsDue, currency, locale)),
                style: theme.textTheme.bodyMedium?.copyWith(color: onCard),
              ),
            if (asDouble(budget.reserved) > 0)
              Text(
                t.budgetReservedLine(formatMoney(budget.reserved, currency, locale)),
                style: theme.textTheme.bodyMedium?.copyWith(color: onCard),
              ),
          ],
        );
      case BudgetStatus.exhausted:
        body = Text(t.budgetExhausted, style: theme.textTheme.bodyLarge?.copyWith(color: onCard));
      case BudgetStatus.noDate:
      case BudgetStatus.datePassed:
        final passed = budget.status == BudgetStatus.datePassed;
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              passed ? t.budgetDatePassed : t.budgetNoDate,
              style: theme.textTheme.bodyLarge?.copyWith(color: onCard),
            ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: () => _pickIncomeDate(context, ref),
              child: Text(passed ? t.updateIncomeDate : t.setIncomeDate),
            ),
          ],
        );
    }

    final showNote = budget.status == BudgetStatus.ok || budget.status == BudgetStatus.exhausted;
    // L'estimation dit honnêtement ce qui n'est pas encore pris en compte.
    final note = !budget.chargesIncluded ? t.budgetNote : (!budget.reservedIncluded ? t.budgetNoteReserved : null);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.wb_sunny_outlined, size: 20, color: onCard),
              const SizedBox(width: 8),
              Expanded(child: Text(t.budgetTitle, style: theme.textTheme.titleSmall?.copyWith(color: onCard))),
            ],
          ),
          const SizedBox(height: 12),
          body,
          if (showNote && note != null) ...[
            const SizedBox(height: 12),
            Text(note, style: theme.textTheme.bodySmall?.copyWith(color: onCard)),
          ],
        ],
      ),
    );
  }
}

class _MonthCard extends StatelessWidget {
  const _MonthCard({required this.data});

  final Dashboard data;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = data.currency;
    final totals = data.totals;
    final comparison = data.comparison;
    final previousLabel = _monthLabel(context, comparison.previousMonth);

    Widget stat(String label, String value, Color color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(color: color, fontFeatures: _tabular),
              ),
            ],
          ),
        );

    final lines = <String>[
      if (comparison.expenseChangePct != null)
        t.comparisonLine(
          t.filterExpenses,
          formatPct(comparison.expenseChangePct!, locale, signed: true),
          previousLabel,
        ),
      if (comparison.incomeChangePct != null)
        t.comparisonLine(
          t.filterIncomes,
          formatPct(comparison.incomeChangePct!, locale, signed: true),
          previousLabel,
        ),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              stat(
                t.filterIncomes,
                '+ ${formatMoney(totals.incomeConfirmed, currency, locale)}',
                flowColor(context, FlowType.income),
              ),
              stat(
                t.filterExpenses,
                '\u2212 ${formatMoney(totals.expense, currency, locale)}',
                flowColor(context, FlowType.expense),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: scheme.outline),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Text(t.monthResult, style: theme.textTheme.titleSmall)),
              Text(
                formatMoney(totals.net, currency, locale),
                style: theme.textTheme.titleMedium?.copyWith(fontFeatures: _tabular),
              ),
            ],
          ),
          if (totals.hasExpectedIncome) ...[
            const SizedBox(height: 8),
            Text(
              t.expectedNote(formatMoney(totals.incomeExpected, currency, locale)),
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          for (final line in lines) ...[
            const SizedBox(height: 6),
            Text(line, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          ],
          if (totals.count == 0) ...[
            const SizedBox(height: 8),
            Text(t.noActivityMonth, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ],
      ),
    );
  }
}

class _CategoriesCard extends StatefulWidget {
  const _CategoriesCard({required this.categories, required this.currency});

  final List<CategoryShare> categories;
  final String currency;

  @override
  State<_CategoriesCard> createState() => _CategoriesCardState();
}

class _CategoriesCardState extends State<_CategoriesCard> {
  static const _collapsedCount = 5;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final all = widget.categories;
    final visible = _expanded ? all : all.take(_collapsedCount).toList();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.categoriesTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 14),
          if (all.isEmpty)
            Text(t.noExpensesMonth, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          for (final share in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CategoryAvatar(code: share.code, type: FlowType.expense, size: 34),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          share.name == null ? '' : t.categoryName(share.code, share.name!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        formatMoney(share.amount, widget.currency, locale),
                        style: theme.textTheme.titleSmall?.copyWith(fontFeatures: _tabular),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: SizedBox(
                            height: 8,
                            child: Stack(
                              children: [
                                Positioned.fill(child: ColoredBox(color: scheme.outline)),
                                FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: (share.sharePct / 100).clamp(0.02, 1.0).toDouble(),
                                  child: ColoredBox(color: scheme.primary),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 56,
                        child: Text(
                          formatPct(share.sharePct, locale),
                          textAlign: TextAlign.right,
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (all.length > _collapsedCount)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(_expanded ? t.showLess : t.showAll),
              ),
            ),
        ],
      ),
    );
  }
}

class _DailyCard extends StatelessWidget {
  const _DailyCard({required this.points});

  final List<DailyPoint> points;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final incomeColor = flowColor(context, FlowType.income);
    final expenseColor = flowColor(context, FlowType.expense);
    final hasActivity = points.any((p) => asDouble(p.income) > 0 || asDouble(p.expense) > 0);

    Widget legend(Color color, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(label, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.dailyTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 14),
          if (!hasActivity)
            Text(t.noActivityMonth, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant))
          else ...[
            Semantics(
              label: t.dailyChartLabel,
              child: SizedBox(
                height: 130,
                width: double.infinity,
                child: CustomPaint(
                  painter: _DailyBarsPainter(
                    points: points,
                    incomeColor: incomeColor,
                    expenseColor: expenseColor,
                    baselineColor: scheme.outline,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${points.first.date.day}', style: theme.textTheme.bodySmall),
                Text('${points.last.date.day}', style: theme.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              children: [legend(incomeColor, t.filterIncomes), legend(expenseColor, t.filterExpenses)],
            ),
          ],
        ],
      ),
    );
  }
}

/// Deux fines barres par jour (revenus et dépenses), à l'échelle de la plus grande valeur du mois.
/// Les valeurs ne servent qu'à fixer une hauteur : aucun calcul d'argent ici.
class _DailyBarsPainter extends CustomPainter {
  _DailyBarsPainter({
    required this.points,
    required this.incomeColor,
    required this.expenseColor,
    required this.baselineColor,
  });

  final List<DailyPoint> points;
  final Color incomeColor;
  final Color expenseColor;
  final Color baselineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    var maxValue = 0.0;
    for (final point in points) {
      maxValue = math.max(maxValue, math.max(asDouble(point.income), asDouble(point.expense)));
    }

    final base = size.height - 1;
    canvas.drawLine(
      Offset(0, base),
      Offset(size.width, base),
      Paint()
        ..color = baselineColor
        ..strokeWidth = 1,
    );
    if (maxValue <= 0) return;

    final slot = size.width / points.length;
    final barWidth = math.max(1.5, math.min(slot * 0.36, 9.0));
    final radius = Radius.circular(math.min(barWidth / 2, 3));
    final usable = size.height - 6;
    final incomePaint = Paint()..color = incomeColor;
    final expensePaint = Paint()..color = expenseColor;

    for (var i = 0; i < points.length; i++) {
      final center = slot * i + slot / 2;
      final income = asDouble(points[i].income);
      final expense = asDouble(points[i].expense);
      if (income > 0) {
        final height = math.max(2.0, income / maxValue * usable);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(center - barWidth - 0.5, base - height, barWidth, height), radius),
          incomePaint,
        );
      }
      if (expense > 0) {
        final height = math.max(2.0, expense / maxValue * usable);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(center + 0.5, base - height, barWidth, height), radius),
          expensePaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DailyBarsPainter old) =>
      old.points != points ||
      old.incomeColor != incomeColor ||
      old.expenseColor != expenseColor ||
      old.baselineColor != baselineColor;
}
