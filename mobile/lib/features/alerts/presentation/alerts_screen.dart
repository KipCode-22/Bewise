import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/alerts_providers.dart';
import '../data/app_alert.dart';
import 'alert_texts.dart';

/// Les alertes à traiter : budget, charges et objectifs. Chacune explique « pourquoi » avec ses chiffres.
class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(alertsProvider);
    final currency = ref.watch(currencyProvider);
    final alerts = async.value;

    final children = <Widget>[];
    if (alerts == null) {
      children.add(
        async.hasError
            ? Column(
                children: [
                  Text(t.alertsError, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: () => ref.invalidate(alertsProvider), child: Text(t.retry)),
                ],
              )
            : const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
      );
    } else if (alerts.isEmpty) {
      children.add(
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outline),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.check_circle_outline, color: scheme.onSecondaryContainer),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.alertsEmptyTitle, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      t.alertsEmptyBody,
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      for (final alert in alerts) {
        children
          ..add(_AlertCard(alert: alert, currency: currency))
          ..add(const SizedBox(height: 12));
      }
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(t.alertsNote, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.alerts, style: theme.textTheme.titleLarge),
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
                ref.invalidate(alertsProvider);
                try {
                  await ref.read(alertsProvider.future);
                } catch (_) {}
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AlertCard extends ConsumerWidget {
  const _AlertCard({required this.alert, required this.currency});

  final AppAlert alert;
  final String currency;

  /// Mène à l'écran où l'on peut agir. `go` change d'onglet : la pile de l'alerte est remplacée.
  void _open(BuildContext context) {
    switch (alert.type) {
      case 'CHARGE_OVERDUE':
      case 'CHARGE_DUE_SOON':
        context.go(Routes.moreRecurring);
      case 'GOAL_OVERDUE':
      case 'GOAL_AT_RISK':
        final id = alert.subjectId;
        context.go(id == null ? Routes.moreGoals : '${Routes.moreGoals}/$id');
      case 'DEBT_OVERDUE':
      case 'DEBT_DUE_SOON':
      case 'RECEIVABLE_OVERDUE':
      case 'RECEIVABLE_DUE_SOON':
        final id = alert.subjectId;
        context.go(id == null ? Routes.moreDebts : '${Routes.moreDebts}/$id');
      default:
        context.go(Routes.budget);
    }
  }

  Future<void> _dismiss(BuildContext context, WidgetRef ref) async {
    final t = AppStrings.of(context);
    try {
      await ref.read(alertActionsProvider).dismiss(alert.key);
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.isNetwork ? t.errNetwork : t.errGeneric)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final high = alert.severity == AlertSeverity.high;
    final accent = high ? scheme.error : scheme.secondary;
    final body = alertBody(t, alert, currency, locale);

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: high ? scheme.error : scheme.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(high ? Icons.error_outline_rounded : Icons.warning_amber_rounded, color: accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.alertTitle(alert.type), style: theme.textTheme.titleSmall),
                      if (body.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(body, style: theme.textTheme.bodyMedium),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            // if (alert.factors.isNotEmpty)
            //   Theme(
            //     data: theme.copyWith(dividerColor: Colors.transparent),
            //     child: ExpansionTile(
            //       tilePadding: const EdgeInsets.only(left: 36, right: 8),
            //       childrenPadding: const EdgeInsets.only(left: 36, right: 16, bottom: 8),
            //       dense: true,
            //       title: Text(t.whyAlert, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            //       children: [
            //         for (final factor in alert.factors)
            //           Padding(
            //             padding: const EdgeInsets.symmetric(vertical: 3),
            //             child: Row(
            //               children: [
            //                 Expanded(
            //                   child: Text(
            //                     t.factorLabel(factor.code),
            //                     style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            //                   ),
            //                 ),
            //                 Text(factorValue(factor, currency, locale), style: theme.textTheme.bodySmall),
            //               ],
            //             ),
            //           ),
            //       ],
            //     ),
            //   ),

            if (alert.factors.isNotEmpty)
              Material(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: Theme(
                  data: theme.copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.only(left: 36, right: 8),
                    childrenPadding: const EdgeInsets.only(left: 36, right: 16, bottom: 8),
                    dense: true,
                    title: Text(
                      t.whyAlert,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    children: [
                      for (final factor in alert.factors)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  t.factorLabel(factor.code, alertType: alert.type),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              Text(
                                factorValue(factor, currency, locale),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                children: [
                  TextButton(onPressed: () => _dismiss(context, ref), child: Text(t.dismissAlert)),
                  TextButton(onPressed: () => _open(context), child: Text(t.seeDetails)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
