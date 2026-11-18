import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';

/// Boîte de confirmation : renvoie `true` seulement si l'utilisateur valide.
Future<bool> confirmDialog(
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
