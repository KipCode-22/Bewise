import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/category_icon.dart';
import '../data/transaction.dart';

/// Une ligne d'opération : icône de catégorie, libellé, détails et montant signé.
/// Les revenus « attendus » sont grisés et marqués : ils ne comptent pas encore dans le solde.
class TransactionTile extends StatelessWidget {
  const TransactionTile({super.key, required this.transaction, required this.currency, this.onTap});

  final Transaction transaction;
  final String currency;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final tx = transaction;

    final categoryLabel = tx.category == null ? null : t.categoryName(tx.category!.code, tx.category!.name);
    final title = tx.description ??
        categoryLabel ??
        (tx.type == FlowType.income ? t.incomeFallbackTitle : t.expenseFallbackTitle);
    final details = <String>[
      if (tx.description != null && categoryLabel != null) categoryLabel,
      if (tx.source != null) tx.source!,
      if (tx.paymentMethod != null) t.paymentLabel(tx.paymentMethod!.api),
    ];
    final sign = tx.type == FlowType.income ? '+' : '\u2212';
    final amountColor = tx.isExpected ? scheme.onSurfaceVariant : flowColor(context, tx.type);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            CategoryAvatar(code: tx.category?.code, type: tx.type),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
                  if (details.isNotEmpty)
                    Text(
                      details.join(' \u00B7 '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$sign ${formatMoney(tx.amount, currency, locale)}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: amountColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (tx.isExpected)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        t.expectedBadge,
                        style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSecondaryContainer),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
