import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/category_icon.dart';

/// Feuille « Que voulez-vous ajouter ? » : une dépense ou un revenu.
Future<void> showAddTransactionSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final t = AppStrings.of(sheetContext);
      final theme = Theme.of(sheetContext);

      Widget option(FlowType type, String title, String subtitle) {
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          leading: CategoryAvatar(
            code: null,
            type: type,
            size: 48,
          ),
          title: Text(title, style: theme.textTheme.titleMedium),
          subtitle: Text(subtitle),
          onTap: () {
            Navigator.of(sheetContext).pop();
            context.push(Routes.transactionNew, extra: type);
          },
        );
      }

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Text(t.addSheetTitle, style: theme.textTheme.titleLarge),
              ),
              option(FlowType.expense, t.addExpense, t.addExpenseSubtitle),
              option(FlowType.income, t.addIncome, t.addIncomeSubtitle),
            ],
          ),
        ),
      );
    },
  );
}
