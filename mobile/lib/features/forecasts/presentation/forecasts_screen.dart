import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../application/forecast_providers.dart';
import '../data/forecast.dart';

const _tabular = [FontFeature.tabularFigures()];

BoxDecoration _card(ColorScheme scheme) => BoxDecoration(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: scheme.outline),
    );

double _num(String value) => double.tryParse(value) ?? 0;

/// Mise en forme d'une hypothèse selon son genre (montant, date, nombre).
String _hypothesisValue(ForecastHypothesis h, String currency, Locale locale) {
  final value = h.value ?? '';
  switch (h.kind) {
    case 'money':
      return formatMoney(value, currency, locale);
    case 'date':
      final date = DateTime.tryParse(value);
      return date == null ? value : formatDate(date, locale);
    default:
      return value;
  }
}

/// Onglet Prévisions (cahier §5.4) : tout est calculé par le serveur et présenté comme une ESTIMATION, avec sa
/// fourchette, son incertitude et ses hypothèses.
class ForecastsScreen extends ConsumerWidget {
  const ForecastsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(forecastProvider);
    final data = async.value;

    Widget content;
    if (data == null) {
      content = async.hasError
          ? Column(
              children: [
                Text(t.forecastError, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => ref.invalidate(forecastProvider), child: Text(t.retry)),
              ],
            )
          : const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
    } else if (!data.sufficientHistory) {
      content = Container(
        padding: const EdgeInsets.all(20),
        decoration: _card(scheme),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.hourglass_empty_rounded, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(child: Text(t.forecastHistoryShort(data.historyDays), style: theme.textTheme.bodyLarge)),
          ],
        ),
      );
    } else {
      content = _ForecastBody(data: data);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.forecastsTitle, style: theme.textTheme.titleLarge),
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
                ref.invalidate(forecastProvider);
                try {
                  await ref.read(forecastProvider.future);
                } catch (_) {}
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  Text(t.forecastIntro, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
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

class _ForecastBody extends StatelessWidget {
  const _ForecastBody({required this.data});

  final Forecast data;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = data.currency;
    String money(String? value) => formatMoney(value, currency, locale);
    final balance = data.balance!;
    final uncertainty = data.uncertainty ?? 'HIGH';
    final nextIncome = data.hypotheses.where((h) => h.code == 'NEXT_INCOME_AMOUNT_UNKNOWN').firstOrNull;

    final riskText = switch (balance.risk) {
      BalanceRisk.likely => t.forecastRiskLikely(formatDate(balance.riskDate!, locale)),
      BalanceRisk.possible => t.forecastRiskPossible(formatDate(balance.riskDate!, locale)),
      BalanceRisk.none => t.forecastNoRisk,
    };
    final riskColor = switch (balance.risk) {
      BalanceRisk.likely => scheme.error,
      BalanceRisk.possible => scheme.onSecondaryContainer,
      BalanceRisk.none => scheme.onSurfaceVariant,
    };

    Widget period(String title, PeriodForecast value, {bool showAlready = false}) => Container(
          padding: const EdgeInsets.all(16),
          decoration: _card(scheme),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              const SizedBox(height: 6),
              Text(
                t.forecastBetween(money(value.total.low), money(value.total.high)),
                style: theme.textTheme.titleMedium?.copyWith(fontFeatures: _tabular),
              ),
              Text(t.forecastAbout(money(value.total.mid)), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              if (showAlready) Text(t.forecastAlreadySpent(money(value.alreadySpent)), style: theme.textTheme.bodySmall),
              Text(t.forecastScheduled(money(value.scheduled)), style: theme.textTheme.bodySmall),
              Text(t.forecastVariable(money(value.variable.mid)), style: theme.textTheme.bodySmall),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(12)),
              child: Text(
                t.uncertaintyLabel(uncertainty),
                style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(t.uncertaintyExplain(uncertainty, data.windowDays), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _card(scheme),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.forecastBalanceTitle, style: theme.textTheme.titleSmall),
              const SizedBox(height: 12),
              Semantics(
                label: t.forecastChartLabel,
                child: SizedBox(
                  height: 180,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _BalanceChartPainter(
                      points: balance.points,
                      start: _num(balance.start),
                      lineColor: scheme.primary,
                      bandColor: scheme.primary.withValues(alpha: 0.14),
                      expectedColor: scheme.secondary,
                      zeroColor: scheme.error,
                      axisColor: scheme.outline,
                      showExpected: balance.hasExpected,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      formatDate(balance.points.first.date, locale),
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      formatDate(balance.points.last.date, locale),
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ],
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _Legend(color: scheme.primary, label: t.forecastLegendMid),
                  _Legend(color: scheme.primary.withValues(alpha: 0.3), label: t.forecastLegendRange),
                  if (balance.hasExpected) _Legend(color: scheme.secondary, label: t.forecastLegendExpected),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                t.forecastLowest(money(balance.lowest), formatDate(balance.lowestDate, locale)),
                style: theme.textTheme.bodyMedium?.copyWith(fontFeatures: _tabular),
              ),
              Text(riskText, style: theme.textTheme.bodyMedium?.copyWith(color: riskColor)),
              if (nextIncome != null) ...[
                const SizedBox(height: 4),
                Text(
                  t.forecastNextIncomeUnknown(_hypothesisValue(nextIncome, currency, locale)),
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        period(t.forecastWeekTitle, data.week!),
        const SizedBox(height: 14),
        period(t.forecastMonthTitle, data.month!, showAlready: true),
        const SizedBox(height: 8),
        Text(t.forecastDailyAverage(money(data.dailyAverage)), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _card(scheme),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.forecastRisingTitle, style: theme.textTheme.titleSmall),
              const SizedBox(height: 6),
              if (data.risingCategories.isEmpty)
                Text(t.forecastRisingNone, style: theme.textTheme.bodyMedium)
              else
                for (final trend in data.risingCategories)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.categoryName(trend.code, trend.name ?? t.noCategory), style: theme.textTheme.bodyLarge),
                        Text(
                          trend.changePct == null
                              ? t.forecastRisingNew(money(trend.recentMonthly))
                              : t.forecastRisingLine(
                                  money(trend.recentMonthly),
                                  money(trend.previousMonthly),
                                  formatPct(trend.changePct!, locale, signed: true),
                                ),
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        if (data.savingsCapacity != null) ...[
          const SizedBox(height: 14),
          _SavingsCard(capacity: data.savingsCapacity!, currency: currency),
        ],
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: () => context.push(Routes.moreAnalysis),
          icon: const Icon(Icons.query_stats_rounded),
          label: Text(t.seeAnalysis),
        ),
        const SizedBox(height: 16),
        Text(t.forecastHypothesesTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        for (final h in data.hypotheses)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '• ${t.forecastHypothesis(h.code, _hypothesisValue(h, currency, locale))}',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

class _SavingsCard extends StatelessWidget {
  const _SavingsCard({required this.capacity, required this.currency});

  final SavingsCapacity capacity;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    String money(String? value) => formatMoney(value, currency, locale);
    final covers = capacity.coversGoals;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.forecastSavingsTitle, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          Text(
            t.forecastSavingsLine(money(capacity.monthly.mid), money(capacity.monthly.low), money(capacity.monthly.high)),
            style: theme.textTheme.titleMedium?.copyWith(fontFeatures: _tabular),
          ),
          Text(
            t.forecastSavingsDetail(money(capacity.income), money(capacity.expense), money(capacity.debtPaid)),
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (capacity.isNegative) ...[
            const SizedBox(height: 6),
            Text(t.forecastSavingsNegative, style: theme.textTheme.bodyMedium),
          ],
          if (covers != null) ...[
            const SizedBox(height: 6),
            Text(
              covers
                  ? t.forecastCoversGoals(money(capacity.goalsMonthlyEffort))
                  : t.forecastShortOfGoals(money(capacity.goalsMonthlyEffort)),
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          // Flexible : un libellé long passe à la ligne au lieu de déborder sur un petit écran.
          Flexible(child: Text(label, style: Theme.of(context).textTheme.labelSmall)),
        ],
      );
}

/// Courbe du solde prévu : bande = fourchette, trait plein = estimation, tirets = si les entrées attendues arrivent,
/// ligne rouge = zéro (seulement si la courbe s'en approche). Les montants ne servent qu'à placer les points.
class _BalanceChartPainter extends CustomPainter {
  _BalanceChartPainter({
    required this.points,
    required this.start,
    required this.lineColor,
    required this.bandColor,
    required this.expectedColor,
    required this.zeroColor,
    required this.axisColor,
    required this.showExpected,
  });

  final List<CurvePoint> points;
  final double start;
  final Color lineColor;
  final Color bandColor;
  final Color expectedColor;
  final Color zeroColor;
  final Color axisColor;
  final bool showExpected;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final lows = points.map((p) => _num(p.low));
    final highs = points.map((p) => _num(p.high));
    final expected = points.map((p) => _num(p.withExpected));
    var minValue = math.min(start, lows.reduce(math.min));
    var maxValue = math.max(start, highs.reduce(math.max));
    if (showExpected) maxValue = math.max(maxValue, expected.reduce(math.max));
    if (minValue > 0 && minValue < maxValue * 0.25) minValue = 0; // montrer zéro s'il est proche
    if (maxValue == minValue) maxValue = minValue + 1;

    double x(int index) => size.width * (index + 1) / points.length;
    double y(double value) => size.height - (value - minValue) / (maxValue - minValue) * size.height;

    // Fourchette.
    final band = Path()..moveTo(0, y(start));
    for (var i = 0; i < points.length; i++) {
      band.lineTo(x(i), y(_num(points[i].high)));
    }
    for (var i = points.length - 1; i >= 0; i--) {
      band.lineTo(x(i), y(_num(points[i].low)));
    }
    band.close();
    canvas.drawPath(band, Paint()..color = bandColor);

    // Zéro.
    if (minValue <= 0 && maxValue >= 0) {
      canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)), Paint()
        ..color = zeroColor
        ..strokeWidth = 1);
    } else {
      canvas.drawLine(Offset(0, size.height), Offset(size.width, size.height), Paint()
        ..color = axisColor
        ..strokeWidth = 1);
    }

    // Avec les entrées attendues (tirets).
    if (showExpected) {
      final paint = Paint()
        ..color = expectedColor
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      var previous = Offset(0, y(start));
      for (var i = 0; i < points.length; i++) {
        final next = Offset(x(i), y(_num(points[i].withExpected)));
        if (i.isEven) canvas.drawLine(previous, next, paint);
        previous = next;
      }
    }

    // Estimation centrale.
    final line = Path()..moveTo(0, y(start));
    for (var i = 0; i < points.length; i++) {
      line.lineTo(x(i), y(_num(points[i].mid)));
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _BalanceChartPainter old) =>
      old.points != points || old.lineColor != lineColor || old.showExpected != showExpected;
}
