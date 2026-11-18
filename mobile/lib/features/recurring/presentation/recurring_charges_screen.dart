import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/navigation/hero_tags.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/category_icon.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/recurring_providers.dart';
import '../data/recurring_charge.dart';
import 'pay_charge_sheet.dart';

/// Liste des charges : ce qu'il faut payer, et quand. Les retards sont signalés en premier.
class RecurringChargesScreen extends ConsumerWidget {
  const RecurringChargesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(recurringChargesProvider);
    final currency = ref.watch(currencyProvider);
    final charges = async.value;

    BoxDecoration card() => BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outline),
        );

    Widget list(List<RecurringCharge> items) => Container(
          clipBehavior: Clip.antiAlias,
          decoration: card(),
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) Divider(height: 1, indent: 72, color: scheme.outline),
                _ChargeTile(
                  charge: items[i],
                  currency: currency,
                  onTap: () => showChargeActions(context, ref, items[i]),
                ),
              ],
            ],
          ),
        );

    final children = <Widget>[];
    if (charges == null) {
      children.add(
        async.hasError
            ? Column(
                children: [
                  Text(t.chargesError, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: () => ref.invalidate(recurringChargesProvider), child: Text(t.retry)),
                ],
              )
            : const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
      );
    } else if (charges.isEmpty) {
      children.add(
        Container(
          padding: const EdgeInsets.all(20),
          decoration: card(),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.event_repeat_outlined, color: scheme.onSecondaryContainer),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.chargesEmptyTitle, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      t.chargesEmptyBody,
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
      final active = charges.where((c) => c.isActive).toList();
      final paused = charges.where((c) => !c.isActive).toList();
      if (active.isNotEmpty) children.add(list(active));
      if (paused.isNotEmpty) {
        children
          ..add(const SizedBox(height: 24))
          ..add(Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(t.chargesPausedTitle, style: theme.textTheme.titleSmall),
          ))
          ..add(list(paused));
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.recurringCharges, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: HeroTags.recurring,
        onPressed: () => context.push(Routes.recurringNew),
        icon: const Icon(Icons.add_rounded),
        label: Text(t.addCharge),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(recurringChargesProvider);
                try {
                  await ref.read(recurringChargesProvider.future);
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

class _ChargeTile extends StatelessWidget {
  const _ChargeTile({required this.charge, required this.currency, required this.onTap});

  final RecurringCharge charge;
  final String currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final now = today();
    final state = charge.dueState(now);
    final days = charge.daysUntilDue(now);

    final statusText = switch (state) {
      DueState.overdue => t.dueOverdue(-days),
      DueState.today => t.dueToday,
      DueState.soon || DueState.later => t.dueInDays(days),
      DueState.paused => t.chargePaused,
    };
    final statusColor = switch (state) {
      DueState.overdue => scheme.error,
      DueState.today || DueState.soon => scheme.onSurface,
      DueState.later || DueState.paused => scheme.onSurfaceVariant,
    };
    final emphasised = state == DueState.overdue || state == DueState.today;
    final categoryLabel =
        charge.category == null ? null : t.categoryName(charge.category!.code, charge.category!.name);
    final details = [
      t.frequencyLabel(charge.frequency.api),
      formatDate(charge.nextDueDate, locale),
      if (categoryLabel != null) categoryLabel,
    ].join(' \u00B7 ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            CategoryAvatar(code: charge.category?.code, type: FlowType.expense, size: 40),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(charge.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    statusText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: statusColor,
                      fontWeight: emphasised ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatMoney(charge.amount, currency, locale),
              style: theme.textTheme.titleSmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Actions possibles sur une charge, dans une feuille en bas d'écran.
Future<void> showChargeActions(BuildContext context, WidgetRef ref, RecurringCharge charge) {
  final t = AppStrings.of(context);
  final theme = Theme.of(context);

  Widget action(BuildContext sheetContext, IconData icon, String label, VoidCallback onTap, {bool danger = false}) {
    final color = danger ? theme.colorScheme.error : null;
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(label, style: TextStyle(color: color)),
      onTap: () {
        Navigator.of(sheetContext).pop();
        onTap();
      },
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(charge.name, style: theme.textTheme.titleMedium),
            ),
          ),
          if (charge.isActive) ...[
            action(sheetContext, Icons.check_circle_outline, t.markPaid, () => showPayChargeSheet(context, charge)),
            action(sheetContext, Icons.skip_next_outlined, t.skipOccurrence, () => _skip(context, ref, charge)),
          ],
          action(sheetContext, Icons.edit_outlined, t.edit, () => context.push(Routes.recurringEdit, extra: charge)),
          action(
            sheetContext,
            charge.isActive ? Icons.pause_circle_outline : Icons.play_circle_outline,
            charge.isActive ? t.pauseCharge : t.resumeCharge,
            () => _setActive(context, ref, charge, active: !charge.isActive),
          ),
          action(
            sheetContext,
            Icons.delete_outline_rounded,
            t.delete,
            () => _delete(context, ref, charge),
            danger: true,
          ),
        ],
      ),
    ),
  );
}

void _snack(BuildContext context, String message) {
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
  bool danger = false,
}) async {
  final t = AppStrings.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(t.cancel)),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(action, style: danger ? TextStyle(color: Theme.of(dialogContext).colorScheme.error) : null),
        ),
      ],
    ),
  );
  return result == true;
}

Future<void> _skip(BuildContext context, WidgetRef ref, RecurringCharge charge) async {
  final t = AppStrings.of(context);
  final ok = await _confirm(context, title: t.skipConfirmTitle, body: t.skipConfirmBody, action: t.skipAction);
  if (!ok || !context.mounted) return;
  try {
    await ref.read(recurringActionsProvider).skip(charge);
    _snack(context, t.chargeSkipped);
  } on ApiException catch (e) {
    _snack(context, t.chargeError(e));
  }
}

Future<void> _setActive(BuildContext context, WidgetRef ref, RecurringCharge charge, {required bool active}) async {
  final t = AppStrings.of(context);
  try {
    await ref.read(recurringActionsProvider).setActive(charge.id, active: active);
  } on ApiException catch (e) {
    _snack(context, t.chargeError(e));
  }
}

Future<void> _delete(BuildContext context, WidgetRef ref, RecurringCharge charge) async {
  final t = AppStrings.of(context);
  final ok = await _confirm(
    context,
    title: t.deleteChargeTitle,
    body: t.deleteChargeBody,
    action: t.delete,
    danger: true,
  );
  if (!ok || !context.mounted) return;
  try {
    await ref.read(recurringActionsProvider).delete(charge.id);
    _snack(context, t.chargeDeleted);
  } on ApiException catch (e) {
    _snack(context, t.chargeError(e));
  }
}
