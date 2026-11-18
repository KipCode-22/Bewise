import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/idempotency.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/picker_field.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/goals_providers.dart';
import '../data/savings_goal.dart';

/// Met de l'argent de côté pour un objectif, ou en reprend.
Future<void> showContributeSheet(BuildContext context, SavingsGoal goal, ContributionKind kind) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ContributeSheet(goal: goal, kind: kind, messengerContext: context),
  );
}

class ContributeSheet extends ConsumerStatefulWidget {
  const ContributeSheet({super.key, required this.goal, required this.kind, required this.messengerContext});

  final SavingsGoal goal;
  final ContributionKind kind;
  final BuildContext messengerContext;

  @override
  ConsumerState<ContributeSheet> createState() => _ContributeSheetState();
}

class _ContributeSheetState extends ConsumerState<ContributeSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();

  /// Générée UNE fois à l'ouverture : si le réseau coupe après l'envoi, un nouvel appui ne met pas
  /// la somme de côté deux fois (le serveur reconnaît la clé).
  final _idempotencyKey = newIdempotencyKey();
  DateTime _date = today();
  bool _saving = false;
  String? _error;

  bool get _isAdd => widget.kind == ContributionKind.add;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = today();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: now.subtract(const Duration(days: 90)),
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => _date = DateTime(picked.year, picked.month, picked.day));
  }

  Future<void> _submit() async {
    final t = AppStrings.of(context);
    if (!_formKey.currentState!.validate()) return;
    final amount = normalizeAmount(_amount.text)!;
    final note = _note.text.trim();

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(goalActionsProvider).contribute(
            widget.goal.id,
            kind: widget.kind,
            amount: amount,
            idempotencyKey: _idempotencyKey,
            contributedOn: toIsoDate(_date) == toIsoDate(today()) ? null : _date,
            note: note.isEmpty ? null : note,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      if (widget.messengerContext.mounted) {
        ScaffoldMessenger.of(widget.messengerContext)
            .showSnackBar(SnackBar(content: Text(_isAdd ? t.goalSetAsideDone : t.goalWithdrawDone)));
      }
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
    final saved = double.tryParse(widget.goal.savedAmount) ?? 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isAdd ? t.setAsideTitle(widget.goal.name) : t.withdrawTitle(widget.goal.name),
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                _isAdd ? t.goalVirtualNote : t.goalSavedNow(formatMoney(widget.goal.savedAmount, currency, locale)),
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              AppTextField(
                controller: _amount,
                label: t.amountLabel,
                hint: '0',
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]'))],
                suffixText: currencyLabel(currency),
                validator: (value) {
                  final normalized = normalizeAmount(value ?? '');
                  if (normalized == null) return t.amountInvalid;
                  final number = double.tryParse(normalized) ?? 0;
                  if (number <= 0) return t.amountPositive;
                  // Simple aide à la saisie : le serveur vérifie de toute façon.
                  if (!_isAdd && number > saved) return t.withdrawTooMuch;
                  return null;
                },
              ),
              const SizedBox(height: 16),
              PickerField(
                label: t.dateLabel,
                value: formatDate(_date, locale),
                icon: Icons.calendar_today_outlined,
                onTap: _pickDate,
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: _note,
                label: t.contributionNoteLabel,
                textInputAction: TextInputAction.done,
                inputFormatters: [LengthLimitingTextInputFormatter(255)],
              ),
              const SizedBox(height: 20),
              if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 16)],
              PrimaryButton(label: _isAdd ? t.setAside : t.withdrawAction, loading: _saving, onPressed: _submit),
            ],
          ),
        ),
      ),
    );
  }
}
