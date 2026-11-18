import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../shared/widgets/category_icon.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/navigation/hero_tags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/flow_type.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/goals_providers.dart';
import '../data/savings_goal.dart';
import 'goal_progress_bar.dart';

/// Liste des objectifs d'épargne, avec leur progression.
class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(goalsProvider);
    final currency = ref.watch(currencyProvider);
    final goals = async.value;

    Widget list(List<SavingsGoal> items) => Column(
          children: [
            for (final goal in items) ...[
              _GoalCard(
                goal: goal,
                currency: currency,
                onTap: () => context.push('${Routes.moreGoals}/${goal.id}'),
              ),
              const SizedBox(height: 12),
            ],
          ],
        );

    final children = <Widget>[];
    if (goals == null) {
      children.add(
        async.hasError
            ? Column(
                children: [
                  Text(t.goalsError, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: () => ref.invalidate(goalsProvider), child: Text(t.retry)),
                ],
              )
            : const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
      );
    } else if (goals.isEmpty) {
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
                child: Icon(Icons.savings_outlined, color: scheme.onSecondaryContainer),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.goalsEmptyTitle, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      t.goalsEmptyBody,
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
      final active = goals.where((g) => !g.isArchived).toList();
      final archived = goals.where((g) => g.isArchived).toList();
      if (active.isNotEmpty) children.add(list(active));
      if (archived.isNotEmpty) {
        children
          ..add(const SizedBox(height: 12))
          ..add(Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(t.goalsArchivedTitle, style: theme.textTheme.titleSmall),
          ))
          ..add(list(archived));
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.savingsGoals, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: HeroTags.goals,
        onPressed: () => context.push(Routes.goalNew),
        icon: const Icon(Icons.add_rounded),
        label: Text(t.newGoal),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(goalsProvider);
                try {
                  await ref.read(goalsProvider.future);
                } catch (_) {}
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.goal, required this.currency, required this.onTap});

  final SavingsGoal goal;
  final String currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final income = flowColor(context, FlowType.income);

    final badge = goal.isArchived
        ? (t.goalArchivedBadge, scheme.onSurfaceVariant)
        : switch (goal.state) {
            GoalState.reached => (t.goalReached, income),
            GoalState.overdue => (t.goalOverdue, scheme.error),
            GoalState.inProgress => null,
          };

    final info = <String>[];
    if (!goal.isArchived && goal.state == GoalState.inProgress) {
      if (goal.deadline == null) {
        info.add(t.goalNoDeadline);
      } else {
        if (goal.weeklyEffort != null && goal.monthlyEffort != null) {
          info.add(
            t.goalEffort(
              formatMoney(goal.weeklyEffort, currency, locale),
              formatMoney(goal.monthlyEffort, currency, locale),
            ),
          );
        }
        info.add(t.goalDueOn(formatDate(goal.deadline!, locale)));
      }
    } else if (!goal.isArchived && goal.state == GoalState.overdue && goal.deadline != null) {
      info.add(t.goalDueOn(formatDate(goal.deadline!, locale)));
    }

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(goal.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                  ),
                  if (badge != null)
                    Text(
                      badge.$1,
                      style: theme.textTheme.bodySmall?.copyWith(color: badge.$2, fontWeight: FontWeight.w700),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              GoalProgressBar(
                percent: goal.progressPct,
                color: goal.state == GoalState.reached ? income : null,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t.goalSavedOf(
                        formatMoney(goal.savedAmount, currency, locale),
                        formatMoney(goal.targetAmount, currency, locale),
                      ),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Text(
                    formatPct(goal.progressPct, locale),
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              for (final line in info) ...[
                const SizedBox(height: 4),
                Text(
                  line,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: goal.state == GoalState.overdue ? scheme.error : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
