import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../application/forecast_providers.dart';
import '../data/forecast.dart';

/// Carte de l'accueil (cahier §6) : la prévision des sorties du mois et le risque sur le solde, clairement marquée
/// « estimation ». Rien ne s'affiche tant que l'historique ne permet pas de prévision.
class ForecastHomeCard extends ConsumerWidget {
  const ForecastHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(forecastProvider).value;
    if (data == null || !data.sufficientHistory || data.month == null || data.balance == null) {
      return const SizedBox.shrink();
    }
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    String money(String? value) => formatMoney(value, data.currency, locale);
    final balance = data.balance!;
    final risk = switch (balance.risk) {
      BalanceRisk.likely => (t.forecastRiskLikely(formatDate(balance.riskDate!, locale)), scheme.error),
      BalanceRisk.possible => (t.forecastRiskPossible(formatDate(balance.riskDate!, locale)), scheme.onSurfaceVariant),
      BalanceRisk.none => (t.forecastLowest(money(balance.lowest), formatDate(balance.lowestDate, locale)), scheme.onSurfaceVariant),
    };

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: scheme.outline)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.go(Routes.moreForecasts),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.insights_outlined, size: 20, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(t.forecastHomeTitle, style: theme.textTheme.titleSmall)),
                    Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  t.forecastHomeMonth(money(data.month!.total.low), money(data.month!.total.high)),
                  style: theme.textTheme.bodyLarge,
                ),
                Text(risk.$1, style: theme.textTheme.bodyMedium?.copyWith(color: risk.$2)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
