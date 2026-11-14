import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/category_icon.dart';
import '../data/category.dart';

/// Résultat du sélecteur : une catégorie, ou « aucune » (category == null).
/// Si la feuille est simplement fermée, showCategoryPicker renvoie null (rien ne change).
class CategoryChoice {
  const CategoryChoice(this.category);

  final Category? category;
}

Future<CategoryChoice?> showCategoryPicker(
  BuildContext context, {
  required List<Category> categories,
  String? selectedId,
  String? noneLabel,
}) {
  return showModalBottomSheet<CategoryChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final t = AppStrings.of(sheetContext);
      final scheme = Theme.of(sheetContext).colorScheme;
      final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.7;

      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          children: [
            if (noneLabel != null)
              ListTile(
                leading: Icon(Icons.layers_clear_outlined, color: scheme.onSurfaceVariant),
                title: Text(noneLabel),
                trailing: selectedId == null ? Icon(Icons.check_rounded, color: scheme.primary) : null,
                onTap: () => Navigator.of(sheetContext).pop(const CategoryChoice(null)),
              ),
            for (final category in categories)
              ListTile(
                leading: CategoryAvatar(code: category.code, type: category.type, size: 40),
                title: Text(t.categoryName(category.code, category.name)),
                trailing: category.id == selectedId ? Icon(Icons.check_rounded, color: scheme.primary) : null,
                onTap: () => Navigator.of(sheetContext).pop(CategoryChoice(category)),
              ),
          ],
        ),
      );
    },
  );
}
