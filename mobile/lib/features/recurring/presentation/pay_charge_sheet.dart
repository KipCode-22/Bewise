import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/picker_field.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/recurring_providers.dart';
import '../data/recurring_charge.dart';

/// Paiement d'une échéance : le montant et la date peuvent différer de ceux prévus (facture plus élevée,
/// paiement fait la veille). Le serveur crée la dépense et programme l'échéance suivante.
Future<void> showPayChargeSheet(BuildContext context, RecurringCharge charge) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => PayChargeSheet(charge: charge, messengerContext: context),
  );
}

class PayChargeSheet extends ConsumerStatefulWidget {
  const PayChargeSheet({super.key, required this.charge, required this.messengerContext});

  final RecurringCharge charge;

  /// Contexte de l'écran sous la feuille : c'est lui qui affiche le message de confirmation.
  final BuildContext messengerContext;

  @override
  ConsumerState<PayChargeSheet> createState() => _PayChargeSheetState();
}

class _PayChargeSheetState extends ConsumerState<PayChargeSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount =
      TextEditingController(text: widget.charge.amount.replaceFirst(RegExp(r'\.0+$'), ''));
  DateTime _date = today();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = today();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: now.subtract(const Duration(days: 90)),
      lastDate: now, // un paiement ne peut pas être daté dans le futur
    );
    if (picked != null && mounted) setState(() => _date = DateTime(picked.year, picked.month, picked.day));
  }

  Future<void> _submit() async {
    final t = AppStrings.of(context);
    if (!_formKey.currentState!.validate()) return;
    final amount = normalizeAmount(_amount.text)!;
    final sameAmount = (double.tryParse(amount) ?? 0) == (double.tryParse(widget.charge.amount) ?? 0);
    final isToday = toIsoDate(_date) == toIsoDate(today());

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(recurringActionsProvider).pay(
            widget.charge,
            amount: sameAmount ? null : amount,
            paidOn: isToday ? null : _date,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      if (widget.messengerContext.mounted) {
        ScaffoldMessenger.of(widget.messengerContext).showSnackBar(SnackBar(content: Text(t.chargePaid)));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.chargeError(e));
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

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t.payChargeTitle(widget.charge.name), style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                t.payChargeHint,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              AppTextField(
                controller: _amount,
                label: t.amountLabel,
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
                label: t.paymentDateLabel,
                value: formatDate(_date, locale),
                icon: Icons.calendar_today_outlined,
                onTap: _pickDate,
              ),
              const SizedBox(height: 20),
              if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 16)],
              PrimaryButton(label: t.payAction, loading: _saving, onPressed: _submit),
            ],
          ),
        ),
      ),
    );
  }
}
