import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../goals/presentation/goal_progress_bar.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/debts_providers.dart';
import '../data/debt.dart';
import 'debt_payment_sheet.dart';
import 'debt_widgets.dart';

const _tabular = [FontFeature.tabularFigures()];

enum _DebtMenu { edit, delete }

/// Détail d'une dette ou d'une créance : reste à payer, échéancier, historique, actions.
class DebtDetailScreen extends ConsumerWidget {
  const DebtDetailScreen({super.key, required this.debtId});

  final String debtId;

  Future<void> _onMenu(BuildContext context, WidgetRef ref, Debt debt, _DebtMenu choice) async {
    final t = AppStrings.of(context);
    try {
      switch (choice) {
        case _DebtMenu.edit:
          await context.push(Routes.debtEdit, extra: debt);
        case _DebtMenu.delete:
          final ok = await confirmDialog(
            context,
            title: debt.isLent ? t.deleteLoanTitle : t.deleteDebtTitle,
            body: t.deleteDebtBody,
            action: t.delete,
            danger: true,
          );
          if (!ok || !context.mounted) return;
          await ref.read(debtActionsProvider).delete(debt.id);
          if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(debt.isLent ? t.loanDeleted : t.debtDeleted)));
            context.pop();
          }
      }
    } on ApiException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.debtError(e))));
    }
  }

  Future<void> _cancelPayment(BuildContext context, WidgetRef ref, Debt debt, DebtPayment payment) async {
    final t = AppStrings.of(context);
    final ok = await confirmDialog(
      context,
      title: t.cancelPaymentTitle,
      body: t.cancelPaymentBody,
      action: t.cancelPaymentAction,
      danger: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(debtActionsProvider).deletePayment(debt.id, payment.id);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.paymentCancelled)));
    } on ApiException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.debtError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = ref.watch(currencyProvider);
    final async = ref.watch(debtDetailProvider(debtId));
    final debt = async.value;
    String money(String? value) => formatMoney(value, currency, locale);

    Widget body;
    if (debt == null) {
      body = async.hasError
          ? Column(
              children: [
                Text(t.debtsError, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => ref.invalidate(debtDetailProvider(debtId)), child: Text(t.retry)),
              ],
            )
          : const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
    } else {
      final lines = <(String, bool)>[
        (debt.isLent ? t.lentOn(formatDate(debt.borrowedOn, locale)) : t.debtBorrowedOn(formatDate(debt.borrowedOn, locale)), false),
        (debt.dueDate == null ? t.debtNoDeadline : t.debtDueOn(formatDate(debt.dueDate!, locale)), false),
        if (debt.hasRate) (t.debtRate(formatPct(double.tryParse(debt.interestRatePct!) ?? 0, locale)), false),
        if (debt.expectedInterest != null && (double.tryParse(debt.expectedInterest!) ?? 0) > 0)
          (t.debtExpectedInterest(money(debt.expectedInterest)), false),
        if ((double.tryParse(debt.interestPaid) ?? 0) > 0)
          (debt.isLent ? t.lentInterestReceived(money(debt.interestPaid)) : t.debtInterestPaid(money(debt.interestPaid)), false),
        if (debt.wasOngoing) (t.debtRepaidBefore(money(debt.repaidBeforeTracking)), false),
        if (debt.status == DebtStatus.overdue) (t.debtOverdueBy(money(debt.overdueAmount), debt.daysOverdue ?? 0), true),
        if (!debt.isSettled && debt.status != DebtStatus.overdue && debt.nextDueDate != null)
          (t.debtNextDue(money(debt.nextDueAmount), formatDate(debt.nextDueDate!, locale)), false),
      ];

      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: debtCardDecoration(scheme),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${debt.isLent ? t.lentRemainingLabel : t.debtRemainingLabel} · ${t.counterpartyTypeLabel(debt.counterpartyType.api)}',
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    DebtStatusBadge(status: debt.status),
                  ],
                ),
                const SizedBox(height: 4),
                Text(money(debt.remainingCapital), style: theme.textTheme.headlineMedium?.copyWith(fontFeatures: _tabular)),
                Text(
                  debt.isLent ? t.lentPrincipalOf(money(debt.principal)) : t.debtPrincipalOf(money(debt.principal)),
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 14),
                GoalProgressBar(
                  percent: debt.progressPct,
                  color: debt.isSettled ? debtStatusColor(context, DebtStatus.settled) : null,
                ),
                const SizedBox(height: 6),
                Text(formatPct(debt.progressPct, locale), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 12),
                for (final (line, alarm) in lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(line, style: theme.textTheme.bodyMedium?.copyWith(color: alarm ? scheme.error : null)),
                  ),
                if (debt.note != null) ...[
                  const SizedBox(height: 4),
                  Text(debt.note!, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ],
            ),
          ),
          if (debt.similarCharges.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: scheme.onSecondaryContainer),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          t.similarChargesTitle,
                          style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSecondaryContainer),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.similarChargesBody(debt.similarCharges.map((c) => '${c.name}, ${money(c.amount)}').join(' ; ')),
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSecondaryContainer),
                  ),
                  const SizedBox(height: 4),
                  TextButton(onPressed: () => context.go(Routes.moreRecurring), child: Text(t.viewRecurringCharges)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: debt.isSettled ? null : () => showDebtPaymentSheet(context, debt),
            child: Text(debt.isLent ? t.recordRepaymentReceived : t.recordRepayment),
          ),
          const SizedBox(height: 12),
          Text(
            debt.isLent ? t.lentSeparationNote : t.debtSeparationNote,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (!debt.countedInBalance) ...[
            const SizedBox(height: 6),
            Text(t.debtNotInBalanceNote, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
          if (debt.schedule.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(t.debtScheduleTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            _Rows(children: [for (final item in debt.schedule) _InstallmentTile(item: item, currency: currency)]),
          ],
          const SizedBox(height: 24),
          Text(t.debtHistoryTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (debt.payments.isEmpty)
            Text(t.noDebtPayments, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant))
          else
            _Rows(
              children: [
                for (final payment in debt.payments)
                  _PaymentTile(
                    payment: payment,
                    currency: currency,
                    received: debt.isLent,
                    onCancel: () => _cancelPayment(context, ref, debt, payment),
                  ),
              ],
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(debt?.counterparty ?? t.debtsTitle, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        actions: [
          if (debt != null)
            PopupMenuButton<_DebtMenu>(
              onSelected: (choice) => _onMenu(context, ref, debt, choice),
              itemBuilder: (_) => [
                PopupMenuItem(value: _DebtMenu.edit, child: Text(t.edit)),
                PopupMenuItem(value: _DebtMenu.delete, child: Text(t.delete)),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(debtDetailProvider(debtId));
                try {
                  await ref.read(debtDetailProvider(debtId).future);
                } catch (_) {}
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                children: [body],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Carte arrondie contenant des lignes séparées par un trait.
class _Rows extends StatelessWidget {
  const _Rows({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: debtCardDecoration(scheme),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, color: scheme.outline),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _InstallmentTile extends StatelessWidget {
  const _InstallmentTile({required this.item, required this.currency});

  final DebtInstallment item;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final color = switch (item.state) {
      InstallmentState.paid => debtStatusColor(context, DebtStatus.settled),
      InstallmentState.late => scheme.error,
      _ => scheme.onSurfaceVariant,
    };
    final icon = switch (item.state) {
      InstallmentState.paid => Icons.check_circle_outline_rounded,
      InstallmentState.late => Icons.error_outline_rounded,
      InstallmentState.partial => Icons.timelapse_rounded,
      InstallmentState.pending => Icons.radio_button_unchecked_rounded,
    };
    final details = [
      formatDate(item.dueDate, locale),
      t.installmentStateLabel(item.state.api),
      if (item.state == InstallmentState.partial || (item.state == InstallmentState.late && (double.tryParse(item.paid) ?? 0) > 0))
        t.installmentAlreadyPaid(formatMoney(item.paid, currency, locale)),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.installmentLabel(item.seq), style: theme.textTheme.titleSmall),
                Text(details, style: theme.textTheme.bodySmall?.copyWith(color: color)),
              ],
            ),
          ),
          Text(formatMoney(item.amount, currency, locale), style: theme.textTheme.titleSmall?.copyWith(fontFeatures: _tabular)),
        ],
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.payment, required this.currency, required this.received, required this.onCancel});

  final DebtPayment payment;
  final String currency;
  final bool received;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    String money(String value) => formatMoney(value, currency, locale);
    final details = [
      formatDate(payment.paidOn, locale),
      if (payment.hasInterest) t.paymentSplit(money(payment.capital), money(payment.interest)),
      if (payment.note != null) payment.note!,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      child: Row(
        children: [
          Icon(received ? Icons.call_received_rounded : Icons.call_made_rounded, color: scheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(money(payment.capital), style: theme.textTheme.titleSmall?.copyWith(fontFeatures: _tabular)),
                Text(
                  details,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          IconButton(tooltip: t.cancelPayment, icon: const Icon(Icons.undo_rounded), onPressed: onCancel),
        ],
      ),
    );
  }
}
