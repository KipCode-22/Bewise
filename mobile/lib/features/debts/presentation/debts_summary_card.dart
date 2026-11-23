import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../data/debt.dart';
import 'debt_widgets.dart';

/// Carte de l'accueil : à rembourser et à recevoir, d'après la synthèse calculée par le serveur.
/// Elle n'apparaît que s'il y a au moins une dette ou une créance en cours.
class DebtsSummaryCard extends StatelessWidget {
  const DebtsSummaryCard({super.key, required this.summary, required this.currency});

  final DebtsSummary summary;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    String money(String? value) => formatMoney(value, currency, locale);
    const tabular = [FontFeature.tabularFigures()];
    final owed = summary.owed;
    final lent = summary.lent;

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: scheme.outline)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go(Routes.moreDebts),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.handshake_outlined, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t.debtsTitle, style: theme.textTheme.titleSmall)),
                  Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                ],
              ),
              if (owed.count > 0) ...[
                const SizedBox(height: 10),
                Text(t.debtsCardOwed(money(owed.remaining)), style: theme.textTheme.titleMedium?.copyWith(fontFeatures: tabular)),
                if (owed.overdueCount > 0)
                  Text(
                    t.debtsCardOverdue(money(owed.overdueAmount)),
                    style: theme.textTheme.bodyMedium?.copyWith(color: debtStatusColor(context, DebtStatus.overdue)),
                  )
                else if (owed.nextDueDate != null)
                  Text(
                    t.debtNextDue(money(owed.nextDueAmount), formatDate(owed.nextDueDate!, locale)),
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
              ],
              if (lent.count > 0) ...[
                const SizedBox(height: 10),
                Text(t.debtsCardLent(money(lent.remaining)), style: theme.textTheme.titleMedium?.copyWith(fontFeatures: tabular)),
                if (lent.overdueCount > 0)
                  Text(
                    t.debtsCardOverdue(money(lent.overdueAmount)),
                    style: theme.textTheme.bodyMedium?.copyWith(color: debtStatusColor(context, DebtStatus.overdue)),
                  ),
                const SizedBox(height: 4),
                Text(t.debtsCardLentNote, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
