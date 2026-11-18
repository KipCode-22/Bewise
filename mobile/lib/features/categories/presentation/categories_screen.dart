import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/hero_tags.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/category_icon.dart';
import '../application/categories_providers.dart';
import '../data/category.dart';

/// Gestion des catégories. Les catégories communes sont en lecture seule ;
/// les personnelles peuvent être ajoutées, renommées et désactivées (jamais supprimées :
/// des opérations passées peuvent y être rattachées).
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  FlowType _type = FlowType.expense;

  Future<void> _run(Future<void> Function() action) async {
    final t = AppStrings.of(context);
    try {
      await action();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.categoryActionError(e))));
    }
  }

  Future<void> _add() async {
    final t = AppStrings.of(context);
    final name = await _askName(title: t.newCategoryTitle);
    if (name == null || !mounted) return;
    await _run(() => ref.read(categoryActionsProvider).create(name, _type));
  }

  Future<void> _rename(Category category) async {
    final t = AppStrings.of(context);
    final name = await _askName(title: t.renameCategoryTitle, initial: category.name);
    if (name == null || name == category.name || !mounted) return;
    await _run(() => ref.read(categoryActionsProvider).rename(category.id, name));
  }

  Future<String?> _askName({required String title, String initial = ''}) {
    return showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title: title, initial: initial),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(manageCategoriesProvider(_type));
    final categories = async.value;

    Widget list;
    if (categories == null) {
      list = async.hasError
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(t.categoriesError, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => ref.invalidate(manageCategoriesProvider),
                    child: Text(t.retry),
                  ),
                ],
              ),
            )
          : const Center(child: CircularProgressIndicator());
    } else {
      list = ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: scheme.outline),
            ),
            child: Column(
              children: [
                for (var i = 0; i < categories.length; i++) ...[
                  if (i > 0) Divider(height: 1, indent: 72, color: scheme.outline),
                  _CategoryRow(
                    category: categories[i],
                    onRename: () => _rename(categories[i]),
                    onToggle: () => _run(
                      () => ref
                          .read(categoryActionsProvider)
                          .setActive(categories[i].id, active: !categories[i].isActive),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.manageCategories, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: HeroTags.categories,
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: Text(t.addCategory),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<FlowType>(
                      segments: [
                        ButtonSegment(value: FlowType.expense, label: Text(t.filterExpenses)),
                        ButtonSegment(value: FlowType.income, label: Text(t.filterIncomes)),
                      ],
                      selected: {_type},
                      showSelectedIcon: false,
                      onSelectionChanged: (selection) => setState(() => _type = selection.first),
                    ),
                  ),
                ),
                Expanded(child: list),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.category, required this.onRename, required this.onToggle});

  final Category category;
  final VoidCallback onRename;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dimmed = !category.isActive;
    final badge = category.isCommon ? t.commonBadge : (dimmed ? t.inactiveBadge : null);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Opacity(opacity: dimmed ? 0.5 : 1, child: CategoryAvatar(code: category.code, type: category.type, size: 40)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.categoryName(category.code, category.name),
                  style: theme.textTheme.titleSmall?.copyWith(color: dimmed ? scheme.onSurfaceVariant : null),
                ),
                if (badge != null)
                  Text(badge, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          if (category.isCommon)
            Tooltip(
              message: t.commonCategoryNote,
              child: Icon(Icons.lock_outline_rounded, size: 20, color: scheme.onSurfaceVariant),
            )
          else
            PopupMenuButton<String>(
              onSelected: (value) => value == 'rename' ? onRename() : onToggle(),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'rename', child: Text(t.rename)),
                PopupMenuItem(value: 'toggle', child: Text(category.isActive ? t.deactivate : t.reactivate)),
              ],
            ),
        ],
      ),
    );
  }
}

/// Saisie du nom d'une catégorie (ajout ou renommage). Le contrôleur vit dans son propre État
/// pour être libéré proprement à la fermeture de la boîte de dialogue.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = AppStrings.of(context).categoryNameRequired);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(labelText: t.categoryNameLabel, errorText: _error),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t.cancel)),
        FilledButton(onPressed: _submit, child: Text(t.save)),
      ],
    );
  }
}
