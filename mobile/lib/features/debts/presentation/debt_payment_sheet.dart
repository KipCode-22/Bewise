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
import '../../../shared/widgets/field_keys.dart';
import '../../../shared/widgets/picker_field.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/debts_providers.dart';
import '../data/debt.dart';

/// Enregistre un remboursement versé (dette) ou reçu (créance).
Future<void> showDebtPaymentSheet(BuildContext context, Debt debt) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DebtPaymentSheet(debt: debt, messengerContext: context),
  );
}

class DebtPaymentSheet extends ConsumerStatefulWidget {
  const DebtPaymentSheet({super.key, required this.debt, required this.messengerContext});

  final Debt debt;
  final BuildContext messengerContext;

  @override
  ConsumerState<DebtPaymentSheet> createState() => _DebtPaymentSheetState();
}

class _DebtPaymentSheetState extends ConsumerState<DebtPaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _capital = TextEditingController();
  final _interest = TextEditingController();
  final _note = TextEditingController();

  /// Générée UNE fois à l'ouverture : si le réseau coupe après l'envoi, un nouvel appui n'enregistre pas
  /// le remboursement deux fois (le serveur reconnaît la clé).
  final _idempotencyKey = newIdempotencyKey();
  DateTime _date = today();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _capital.dispose();
    _interest.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = today();
    final borrowed = widget.debt.borrowedOn;
    final first = DateTime(borrowed.year, borrowed.month, borrowed.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(first) ? first : _date,
      firstDate: first.isAfter(now) ? now : first,
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => _date = DateTime(picked.year, picked.month, picked.day));
  }

  /// Champ vide = 0. Null si le texte n'est pas un montant.
  String? _amountOrZero(String text) => text.trim().isEmpty ? '0' : normalizeAmount(text);

  Future<void> _submit() async {
    final t = AppStrings.of(context);
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    final capital = _amountOrZero(_capital.text)!;
    final interest = _amountOrZero(_interest.text)!;
    if ((double.tryParse(capital) ?? 0) + (double.tryParse(interest) ?? 0) <= 0) {
      setState(() => _error = t.paymentEmpty);
      return;
    }
    final note = _note.text.trim();

    setState(() => _saving = true);
    try {
      await ref.read(debtActionsProvider).addPayment(
            widget.debt.id,
            capital: capital,
            interest: interest,
            idempotencyKey: _idempotencyKey,
            paidOn: toIsoDate(_date) == toIsoDate(today()) ? null : _date,
            note: note.isEmpty ? null : note,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      if (widget.messengerContext.mounted) {
        ScaffoldMessenger.of(widget.messengerContext).showSnackBar(SnackBar(content: Text(t.repaymentRecorded)));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.debtError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = ref.watch(currencyProvider);
    final debt = widget.debt;
    final remaining = double.tryParse(debt.remainingCapital) ?? 0;
    final formatter = FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]'));

    String? validator(String? value, {required bool capital}) {
      if ((value ?? '').trim().isEmpty) return null;
      final normalized = normalizeAmount(value!);
      if (normalized == null) return t.amountInvalid;
      // Simple aide à la saisie : le serveur vérifie de toute façon.
      if (capital && (double.tryParse(normalized) ?? 0) > remaining) return t.capitalTooMuch;
      return null;
    }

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
                debt.isLent ? t.repaymentFromTitle(debt.counterparty) : t.repayTitle(debt.counterparty),
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                t.remainingNow(formatMoney(debt.remainingCapital, currency, locale)),
                style: theme.textTheme.bodyMedium,
              ),
              if (debt.nextDueDate != null && debt.nextDueAmount != null)
                Text(
                  t.debtNextDue(formatMoney(debt.nextDueAmount, currency, locale), formatDate(debt.nextDueDate!, locale)),
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              const SizedBox(height: 20),
              AppTextField(
                key: FieldKeys.paymentCapital,
                controller: _capital,
                label: t.capitalLabel,
                hint: '0',
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [formatter],
                suffixText: currencyLabel(currency),
                validator: (value) => validator(value, capital: true),
              ),
              const SizedBox(height: 16),
              AppTextField(
                key: FieldKeys.paymentInterest,
                controller: _interest,
                label: t.interestLabel,
                hint: '0',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [formatter],
                suffixText: currencyLabel(currency),
                validator: (value) => validator(value, capital: false),
              ),
              const SizedBox(height: 16),
              PickerField(
                label: t.paymentDateLabel,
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
              const SizedBox(height: 12),
              Text(
                debt.isLent ? t.repaymentHintLent : t.repaymentHintOwed,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 16)],
              PrimaryButton(
                label: debt.isLent ? t.recordRepaymentReceived : t.recordRepayment,
                loading: _saving,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
