import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../application/transaction_providers.dart';

/// Demande confirmation puis supprime l'opération. Renvoie true si elle a bien été supprimée.
/// Partagé par l'écran de modification et le balayage dans la liste.
Future<bool> confirmAndDeleteTransaction(BuildContext context, WidgetRef ref, String id) async {
  final t = AppStrings.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(t.deleteConfirmTitle),
      content: Text(t.deleteConfirmBody),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(t.cancel)),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(t.delete, style: TextStyle(color: Theme.of(dialogContext).colorScheme.error)),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;

  try {
    await ref.read(transactionActionsProvider).delete(id);
  } on ApiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.transactionError(e))));
    }
    return false;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.deletedMessage)));
  }
  return true;
}
