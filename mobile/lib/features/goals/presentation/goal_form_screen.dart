import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/picker_field.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/goals_providers.dart';
import '../data/savings_goal.dart';

/// Création et modification d'un objectif. En modification, seuls les champs changés sont envoyés.
/// Valeurs proposées à l'ouverture d'un NOUVEL objectif (ex. « Créer un objectif » depuis le simulateur).
class GoalDraft {
  const GoalDraft({this.name, this.target, this.deadline});

  final String? name;
  final String? target;
  final DateTime? deadline;
}

class GoalFormScreen extends ConsumerStatefulWidget {
  const GoalFormScreen({super.key, this.existing, this.draft});

  final SavingsGoal? existing;
  final GoalDraft? draft;

  @override
  ConsumerState<GoalFormScreen> createState() => _GoalFormScreenState();
}

class _GoalFormScreenState extends ConsumerState<GoalFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _target = TextEditingController();
  final _description = TextEditingController();

  GoalPriority _priority = GoalPriority.medium;
  DateTime? _deadline;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final goal = widget.existing;
    if (goal != null) {
      _name.text = goal.name;
      _target.text = goal.targetAmount.replaceFirst(RegExp(r'\.0+$'), '');
      _description.text = goal.description ?? '';
      _priority = goal.priority;
      final deadline = goal.deadline;
      _deadline = deadline == null ? null : DateTime(deadline.year, deadline.month, deadline.day);
      return;
    }
    final draft = widget.draft;
    if (draft != null) {
      _name.text = draft.name ?? '';
      _target.text = (draft.target ?? '').replaceFirst(RegExp(r'\.0+$'), '');
      final deadline = draft.deadline;
      _deadline = deadline == null ? null : DateTime(deadline.year, deadline.month, deadline.day);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final now = today();
    final current = _deadline;
    final initial = current == null || current.isBefore(now) ? now.add(const Duration(days: 30)) : current;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: DateTime(now.year + 10, now.month, now.day),
    );
    if (picked != null && mounted) setState(() => _deadline = DateTime(picked.year, picked.month, picked.day));
  }

  bool _sameDay(DateTime? a, DateTime? b) =>
      (a == null && b == null) || (a != null && b != null && toIsoDate(a) == toIsoDate(b));

  Map<String, dynamic> _changes(SavingsGoal goal, String name, String target, String description) {
    final changes = <String, dynamic>{};
    if (name != goal.name) changes['name'] = name;
    if ((double.tryParse(target) ?? 0) != (double.tryParse(goal.targetAmount) ?? 0)) changes['target_amount'] = target;
    if (!_sameDay(_deadline, goal.deadline)) changes['deadline'] = _deadline == null ? null : toIsoDate(_deadline!);
    if (_priority != goal.priority) changes['priority'] = _priority.api;
    if (description != (goal.description ?? '')) changes['description'] = description.isEmpty ? null : description;
    return changes;
  }

  Future<void> _save() async {
    final t = AppStrings.of(context);
    if (!_formKey.currentState!.validate()) return;

    final name = _name.text.trim();
    final target = normalizeAmount(_target.text)!;
    final description = _description.text.trim();

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final actions = ref.read(goalActionsProvider);
      final existing = widget.existing;
      if (existing == null) {
        await actions.create({
          'name': name,
          'target_amount': target,
          'priority': _priority.api,
          if (_deadline != null) 'deadline': toIsoDate(_deadline!),
          if (description.isNotEmpty) 'description': description,
        });
      } else {
        final changes = _changes(existing, name, target, description);
        if (changes.isNotEmpty) await actions.update(existing.id, changes);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.goalSaved)));
      context.pop();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.goalError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context);
    final currency = ref.watch(currencyProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? t.editGoalTitle : t.newGoal, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  AppTextField(
                    controller: _name,
                    label: t.goalNameLabel,
                    hint: t.goalNameHint,
                    autofocus: !_isEdit,
                    inputFormatters: [LengthLimitingTextInputFormatter(60)],
                    validator: (value) => (value ?? '').trim().isEmpty ? t.goalNameRequired : null,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _target,
                    label: t.goalTargetLabel,
                    hint: '0',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]'))],
                    suffixText: currencyLabel(currency),
                    validator: (value) {
                      final normalized = normalizeAmount(value ?? '');
                      if (normalized == null) return t.amountInvalid;
                      if ((double.tryParse(normalized) ?? 0) <= 0) return t.amountPositive;
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  PickerField(
                    label: t.goalDeadlineLabel,
                    value: _deadline == null ? null : formatDate(_deadline!, locale),
                    icon: Icons.calendar_today_outlined,
                    onTap: _pickDeadline,
                  ),
                  if (_deadline != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => setState(() => _deadline = null),
                        child: Text(t.goalNoDeadline),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(t.priorityTitle, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final priority in GoalPriority.values)
                        ChoiceChip(
                          label: Text(t.priorityLabel(priority.api)),
                          selected: _priority == priority,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _priority = priority),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _description,
                    label: t.descriptionLabel,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [LengthLimitingTextInputFormatter(255)],
                  ),
                  const SizedBox(height: 24),
                  if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 16)],
                  PrimaryButton(label: t.save, loading: _saving, onPressed: _save),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
