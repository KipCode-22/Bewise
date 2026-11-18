import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/category_icon.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/goals_providers.dart';
import '../data/savings_goal.dart';
import 'contribute_sheet.dart';
import 'goal_progress_bar.dart';

enum _GoalMenu { edit, archive, delete }

/// Détail d'un objectif : progression, effort conseillé, actions et historique des mises de côté.
class GoalDetailScreen extends ConsumerWidget {
  const GoalDetailScreen({super.key, required this.goalId});

  final String goalId;

  Future<void> _onMenu(BuildContext context, WidgetRef ref, SavingsGoal goal, _GoalMenu choice) async {
    final t = AppStrings.of(context);
    try {
      switch (choice) {
        case _GoalMenu.edit:
          await context.push(Routes.goalEdit, extra: goal);
        case _GoalMenu.archive:
          if (!goal.isArchived) {
            // Archiver libère l'argent mis de côté : on explique pourquoi et comment éviter un double comptage.
            final ok = await confirmDialog(
              context,
              title: t.archiveConfirmTitle,
              body: t.archiveConfirmBody,
              action: t.archiveGoal,
            );
            if (!ok || !context.mounted) return;
          }
          await ref.read(goalActionsProvider).setArchived(goal.id, archived: !goal.isArchived);
        case _GoalMenu.delete:
          final ok = await confirmDialog(
            context,
            title: t.deleteGoalTitle,
            body: t.deleteGoalBody,
            action: t.delete,
            danger: true,
          );
          if (!ok || !context.mounted) return;
          await ref.read(goalActionsProvider).delete(goal.id);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.goalDeleted)));
            context.pop();
          }
      }
    } on ApiException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.goalError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = ref.watch(currencyProvider);
    final async = ref.watch(goalDetailProvider(goalId));
    final goal = async.value;
    final income = flowColor(context, FlowType.income);
    const tabular = [FontFeature.tabularFigures()];

    Widget body;
    if (goal == null) {
      body = async.hasError
          ? Column(
              children: [
                Text(t.goalsError, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => ref.invalidate(goalDetailProvider(goalId)), child: Text(t.retry)),
              ],
            )
          : const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
    } else {
      final lines = <String>[];
      if (goal.state == GoalState.reached) {
        lines.add(t.goalReached);
      } else {
        lines.add(t.goalRemaining(formatMoney(goal.remainingAmount, currency, locale)));
        if (goal.deadline != null) lines.add(t.goalDueOn(formatDate(goal.deadline!, locale)));
        if (goal.weeklyEffort != null && goal.monthlyEffort != null) {
          lines.add(
            t.goalEffort(
              formatMoney(goal.weeklyEffort, currency, locale),
              formatMoney(goal.monthlyEffort, currency, locale),
            ),
          );
        }
        if (goal.state == GoalState.overdue) lines.add(t.goalOverdue);
      }

      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: scheme.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (goal.isArchived) ...[
                  Text(t.goalArchivedBadge, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 4),
                ],
                Text(
                  formatMoney(goal.savedAmount, currency, locale),
                  style: theme.textTheme.headlineMedium?.copyWith(fontFeatures: tabular),
                ),
                Text(
                  t.goalOf(formatMoney(goal.targetAmount, currency, locale)),
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 14),
                GoalProgressBar(percent: goal.progressPct, color: goal.state == GoalState.reached ? income : null),
                const SizedBox(height: 6),
                Text(
                  formatPct(goal.progressPct, locale),
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(line, style: theme.textTheme.bodyMedium),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: goal.isArchived ? null : () => showContributeSheet(context, goal, ContributionKind.add),
                  child: Text(t.setAside),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: goal.isArchived || !goal.hasSavedMoney
                      ? null
                      : () => showContributeSheet(context, goal, ContributionKind.withdraw),
                  child: Text(t.withdrawAction),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(t.goalVirtualNote, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 24),
          Text(t.goalHistoryTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (goal.contributions.isEmpty)
            Text(t.noContributions, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant))
          else
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: scheme.outline),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < goal.contributions.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: scheme.outline),
                    _ContributionTile(contribution: goal.contributions[i], currency: currency),
                  ],
                ],
              ),
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(goal?.name ?? t.savingsGoals, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        actions: [
          if (goal != null)
            PopupMenuButton<_GoalMenu>(
              onSelected: (choice) => _onMenu(context, ref, goal, choice),
              itemBuilder: (_) => [
                PopupMenuItem(value: _GoalMenu.edit, child: Text(t.edit)),
                PopupMenuItem(
                  value: _GoalMenu.archive,
                  child: Text(goal.isArchived ? t.unarchiveGoal : t.archiveGoal),
                ),
                PopupMenuItem(value: _GoalMenu.delete, child: Text(t.delete)),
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
                ref.invalidate(goalDetailProvider(goalId));
                try {
                  await ref.read(goalDetailProvider(goalId).future);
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

class _ContributionTile extends StatelessWidget {
  const _ContributionTile({required this.contribution, required this.currency});

  final GoalContribution contribution;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final isAdd = contribution.kind == ContributionKind.add;
    final details = [
      formatDate(contribution.contributedOn, locale),
      if (contribution.note != null) contribution.note!,
    ].join(' \u00B7 ');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(isAdd ? Icons.add_circle_outline : Icons.remove_circle_outline, color: scheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(isAdd ? t.contributionAddedLabel : t.contributionWithdrawLabel, style: theme.textTheme.titleSmall),
                Text(
                  details,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Text(
            '${isAdd ? '+' : '\u2212'} ${formatMoney(contribution.amount, currency, locale)}',
            style: theme.textTheme.titleSmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}
