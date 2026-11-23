import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/field_keys.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/debts_providers.dart';
import '../data/debt.dart';
import 'debt_widgets.dart';

/// Compare deux stratégies de remboursement. Tout est calculé par le serveur (estimation explicable).
class DebtStrategyScreen extends ConsumerStatefulWidget {
  const DebtStrategyScreen({super.key});

  @override
  ConsumerState<DebtStrategyScreen> createState() => _DebtStrategyScreenState();
}

class _DebtStrategyScreenState extends ConsumerState<DebtStrategyScreen> {
  final _budget = TextEditingController();

  /// Budget envoyé au serveur (texte). Null : seulement l'ordre conseillé, sans simulation.
  String? _submitted;
  String? _budgetError;

  @override
  void dispose() {
    _budget.dispose();
    super.dispose();
  }

  void _compare() {
    final t = AppStrings.of(context);
    FocusScope.of(context).unfocus();
    final normalized = normalizeAmount(_budget.text);
    if (normalized == null || (double.tryParse(normalized) ?? 0) <= 0) {
      setState(() => _budgetError = t.amountPositive);
      return;
    }
    setState(() {
      _budgetError = null;
      _submitted = normalized;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = ref.watch(currencyProvider);
    final async = ref.watch(debtStrategyProvider(_submitted));
    final data = async.value;

    final children = <Widget>[
      Text(t.strategyIntro, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AppTextField(
              key: FieldKeys.monthlyBudget,
              controller: _budget,
              label: t.monthlyBudgetLabel,
              hint: '0',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]'))],
              suffixText: currencyLabel(currency),
              errorText: _budgetError,
              onSubmitted: (_) => _compare(),
            ),
          ),
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: FilledButton(onPressed: _compare, child: Text(t.compareAction)),
          ),
        ],
      ),
      const SizedBox(height: 16),
    ];

    if (data == null) {
      children.add(
        async.hasError
            ? Column(
                children: [
                  Text(t.debtsError, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => ref.invalidate(debtStrategyProvider(_submitted)),
                    child: Text(t.retry),
                  ),
                ],
              )
            : const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
      );
    } else if (!data.hasDebts) {
      children.add(Text(t.strategyEmpty, style: theme.textTheme.bodyLarge));
    } else {
      if ((double.tryParse(data.minimumMonthly) ?? 0) > 0) {
        children
          ..add(Text(
            t.minimumMonthlyLine(formatMoney(data.minimumMonthly, currency, locale)),
            style: theme.textTheme.bodyMedium,
          ))
          ..add(const SizedBox(height: 12));
      }
      final cheapest = data.cheapest;
      final saved = double.tryParse(data.interestSaved ?? '') ?? 0;
      if (cheapest != null) {
        children
          ..add(
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(20)),
              child: Text(
                saved > 0
                    ? t.strategyCheapest(t.strategyName(cheapest.api), formatMoney(data.interestSaved, currency, locale))
                    : t.strategySame,
                style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSecondaryContainer),
              ),
            ),
          )
          ..add(const SizedBox(height: 14));
      }
      for (final result in [data.avalanche, data.snowball]) {
        children
          ..add(_StrategyCard(
            result: result,
            currency: currency,
            simulated: data.monthlyBudget != null,
            chosen: cheapest == result.kind && saved > 0,
          ))
          ..add(const SizedBox(height: 14));
      }
      children.add(
        Text(t.strategyEstimateNote, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.repaymentStrategies, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

class _StrategyCard extends StatelessWidget {
  const _StrategyCard({required this.result, required this.currency, required this.simulated, required this.chosen});

  final StrategyResult result;
  final String currency;
  final bool simulated;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    const tabular = [FontFeature.tabularFigures()];

    final summary = <String>[];
    if (simulated && result.feasible) {
      if (result.months != null) summary.add(t.strategyMonths(result.months!));
      if (result.totalInterest != null) summary.add(t.strategyInterest(formatMoney(result.totalInterest, currency, locale)));
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: debtCardDecoration(scheme).copyWith(
        border: Border.all(color: chosen ? scheme.primary : scheme.outline, width: chosen ? 2 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(t.strategyName(result.kind.api), style: theme.textTheme.titleMedium)),
              if (chosen)
                Text(
                  t.strategyChosenBadge,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(t.strategyExplain(result.kind.api), style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          for (var i = 0; i < result.order.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: scheme.primaryContainer,
                    child: Text('${i + 1}', style: theme.textTheme.labelSmall?.copyWith(color: scheme.onPrimaryContainer)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(result.order[i].counterparty, style: theme.textTheme.titleSmall),
                        Text(
                          [
                            (double.tryParse(result.order[i].interestRatePct) ?? 0) > 0
                                ? t.strategyRateLine(formatPct(double.parse(result.order[i].interestRatePct), locale))
                                : t.strategyNoRate,
                            if (result.order[i].paidOffMonth != null) t.strategyPaidOff(result.order[i].paidOffMonth!),
                          ].join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    formatMoney(result.order[i].remaining, currency, locale),
                    style: theme.textTheme.bodyMedium?.copyWith(fontFeatures: tabular),
                  ),
                ],
              ),
            ),
          if (simulated && !result.feasible) ...[
            const SizedBox(height: 8),
            Text(t.strategyInfeasible, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error)),
          ],
          for (final line in summary) ...[
            const SizedBox(height: 6),
            Text(line, style: theme.textTheme.bodyLarge),
          ],
        ],
      ),
    );
  }
}
