import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/hero_tags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../dashboard/application/dashboard_providers.dart';
import '../../goals/presentation/goal_progress_bar.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/debts_providers.dart';
import '../data/debt.dart';
import 'debt_form_screen.dart';
import 'debt_widgets.dart';

/// Dettes et créances : deux onglets, « À rembourser » et « À recevoir ».
class DebtsScreen extends ConsumerStatefulWidget {
  const DebtsScreen({super.key});

  @override
  ConsumerState<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends ConsumerState<DebtsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)..addListener(_onTab);

  void _onTab() {
    if (!_tabs.indexIsChanging) setState(() {}); // le bouton « Nouveau » suit l'onglet affiché
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  DebtDirection get _direction => _tabs.index == 0 ? DebtDirection.owed : DebtDirection.lent;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final async = ref.watch(debtsProvider);
    // Les totaux viennent du serveur (synthèse du tableau de bord) : l'application n'additionne rien.
    final summary = ref.watch(currentDashboardProvider).value?.debts;

    return Scaffold(
      appBar: AppBar(
        title: Text(t.debtsTitle, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
            tooltip: t.repaymentStrategies,
            icon: const Icon(Icons.insights_outlined),
            onPressed: () => context.push(Routes.moreDebtStrategy),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [Tab(text: t.debtsTabOwed), Tab(text: t.debtsTabLent)],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: HeroTags.debts,
        onPressed: () => context.push(Routes.debtNew, extra: DebtFormArgs(direction: _direction)),
        icon: const Icon(Icons.add_rounded),
        label: Text(_direction == DebtDirection.owed ? t.newDebt : t.newLoan),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabs,
          children: [
            for (final direction in DebtDirection.values)
              _DebtList(
                direction: direction,
                async: async,
                side: summary == null ? null : (direction == DebtDirection.owed ? summary.owed : summary.lent),
              ),
          ],
        ),
      ),
    );
  }
}

class _DebtList extends ConsumerWidget {
  const _DebtList({required this.direction, required this.async, required this.side});

  final DebtDirection direction;
  final AsyncValue<List<Debt>> async;
  final DebtSideSummary? side;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = ref.watch(currencyProvider);
    final owed = direction == DebtDirection.owed;
    final all = async.value;

    final children = <Widget>[];
    if (all == null) {
      children.add(
        async.hasError
            ? Column(
                children: [
                  Text(t.debtsError, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: () => ref.invalidate(debtsProvider), child: Text(t.retry)),
                ],
              )
            : const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
      );
    } else {
      final items = all.where((d) => d.direction == direction).toList();
      final open = items.where((d) => !d.isSettled).toList();
      final settled = items.where((d) => d.isSettled).toList();

      if (items.isEmpty) {
        children.add(
          Container(
            padding: const EdgeInsets.all(20),
            decoration: debtCardDecoration(scheme),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CounterpartyAvatar(type: CounterpartyType.individual, lent: !owed),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(owed ? t.debtsOwedEmptyTitle : t.debtsLentEmptyTitle, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        owed ? t.debtsOwedEmptyBody : t.debtsLentEmptyBody,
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
        final total = side;
        if (total != null && total.count > 0) {
          children
            ..add(
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 4),
                child: Text(
                  owed
                      ? t.debtsOwedTotal(formatMoney(total.remaining, currency, locale))
                      : t.debtsLentTotal(formatMoney(total.remaining, currency, locale)),
                  style: theme.textTheme.titleMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            )
            ..add(
              total.overdueCount > 0
                  ? Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 12),
                      child: Text(
                        t.debtsOverdueLine(formatMoney(total.overdueAmount, currency, locale)),
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
                      ),
                    )
                  : const SizedBox(height: 8),
            );
        }
        for (final debt in open) {
          children
            ..add(_DebtCard(debt: debt, currency: currency))
            ..add(const SizedBox(height: 12));
        }
        if (settled.isNotEmpty) {
          children
            ..add(const SizedBox(height: 8))
            ..add(Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(t.debtsSettledTitle, style: theme.textTheme.titleSmall),
            ));
          for (final debt in settled) {
            children
              ..add(_DebtCard(debt: debt, currency: currency))
              ..add(const SizedBox(height: 12));
          }
        }
      }
      if (!owed && items.isNotEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              t.debtsCardLentNote,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        );
      }
    }

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(debtsProvider);
            ref.invalidate(currentDashboardProvider);
            try {
              await ref.read(debtsProvider.future);
            } catch (_) {}
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
            children: children,
          ),
        ),
      ),
    );
  }
}

class _DebtCard extends StatelessWidget {
  const _DebtCard({required this.debt, required this.currency});

  final Debt debt;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);

    final info = <(String, bool)>[]; // (texte, en rouge ?)
    if (debt.status == DebtStatus.overdue) {
      info.add((t.debtOverdueBy(formatMoney(debt.overdueAmount, currency, locale), debt.daysOverdue ?? 0), true));
    } else if (!debt.isSettled && debt.nextDueDate != null) {
      info.add((
        t.debtNextDue(formatMoney(debt.nextDueAmount, currency, locale), formatDate(debt.nextDueDate!, locale)),
        false,
      ));
    } else if (!debt.isSettled && debt.dueDate == null) {
      info.add((t.debtNoDeadline, false));
    }

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: scheme.outline)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('${Routes.moreDebts}/${debt.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CounterpartyAvatar(type: debt.counterpartyType, lent: debt.isLent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          debt.counterparty,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        Text(
                          '${t.counterpartyTypeLabel(debt.counterpartyType.api)} · ${t.repaymentModeLabel(debt.repaymentMode.api)}',
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  DebtStatusBadge(status: debt.status),
                ],
              ),
              const SizedBox(height: 12),
              GoalProgressBar(
                percent: debt.progressPct,
                color: debt.isSettled ? debtStatusColor(context, DebtStatus.settled) : null,
              ),
              const SizedBox(height: 8),
              Text(
                t.debtRemainingOf(
                  formatMoney(debt.remainingCapital, currency, locale),
                  formatMoney(debt.principal, currency, locale),
                ),
                style: theme.textTheme.bodyMedium,
              ),
              for (final (line, alarm) in info) ...[
                const SizedBox(height: 4),
                Text(
                  line,
                  style: theme.textTheme.bodySmall?.copyWith(color: alarm ? scheme.error : scheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
