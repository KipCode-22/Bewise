import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/field_keys.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/picker_field.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../categories/application/categories_providers.dart';
import '../../categories/presentation/category_picker_sheet.dart';
import '../../transactions/application/transaction_providers.dart';
import '../application/recurring_providers.dart';
import '../../transactions/data/transaction.dart';
import '../data/recurring_charge.dart';

/// Création et modification d'une charge. En modification, seuls les champs changés sont envoyés.
/// Valeurs proposées à l'ouverture d'une NOUVELLE charge (ex. une dépense qui revient, repérée par l'analyse).
class ChargeDraft {
  const ChargeDraft({this.name, this.amount, this.frequency, this.category, this.nextDueDate});

  final String? name;
  final String? amount;
  final ChargeFrequency? frequency;
  final CategoryRef? category;
  final DateTime? nextDueDate;
}

class RecurringChargeFormScreen extends ConsumerStatefulWidget {
  const RecurringChargeFormScreen({super.key, this.existing, this.draft});

  final RecurringCharge? existing;
  final ChargeDraft? draft;

  @override
  ConsumerState<RecurringChargeFormScreen> createState() => _RecurringChargeFormScreenState();
}

class _RecurringChargeFormScreenState extends ConsumerState<RecurringChargeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _description = TextEditingController();

  String? _categoryId;
  String? _categoryCode;
  String? _categoryName;
  ChargeFrequency _frequency = ChargeFrequency.monthly;
  DateTime _dueDate = today();
  bool _saving = false;
  bool _categoryMissing = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final charge = widget.existing;
    if (charge != null) {
      _name.text = charge.name;
      _amount.text = charge.amount.replaceFirst(RegExp(r'\.0+$'), '');
      _description.text = charge.description ?? '';
      _categoryId = charge.category?.id;
      _categoryCode = charge.category?.code;
      _categoryName = charge.category?.name;
      _frequency = charge.frequency;
      _dueDate = DateTime(charge.nextDueDate.year, charge.nextDueDate.month, charge.nextDueDate.day);
      return;
    }
    final draft = widget.draft;
    if (draft != null) {
      _name.text = draft.name ?? '';
      _amount.text = (draft.amount ?? '').replaceFirst(RegExp(r'\.0+$'), '');
      _categoryId = draft.category?.id;
      _categoryCode = draft.category?.code;
      _categoryName = draft.category?.name;
      _frequency = draft.frequency ?? _frequency;
      final due = draft.nextDueDate;
      if (due != null) _dueDate = DateTime(due.year, due.month, due.day);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final t = AppStrings.of(context);
    try {
      final categories = await ref.read(categoriesProvider(FlowType.expense).future);
      if (!mounted) return;
      final choice = await showCategoryPicker(context, categories: categories, selectedId: _categoryId);
      final category = choice?.category;
      if (category == null || !mounted) return;
      setState(() {
        _categoryId = category.id;
        _categoryCode = category.code;
        _categoryName = category.name;
        _categoryMissing = false;
      });
    } on ApiException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.categoriesError)));
    }
  }

  Future<void> _pickDate() async {
    final now = today();
    final first = now.subtract(const Duration(days: 365));
    final last = DateTime(now.year + 5, now.month, now.day);
    final initial = _dueDate.isBefore(first) ? first : (_dueDate.isAfter(last) ? last : _dueDate);
    final picked = await showDatePicker(context: context, initialDate: initial, firstDate: first, lastDate: last);
    if (picked != null && mounted) setState(() => _dueDate = DateTime(picked.year, picked.month, picked.day));
  }

  Map<String, dynamic> _changes(RecurringCharge charge, String name, String amount, String description) {
    final changes = <String, dynamic>{};
    if (name != charge.name) changes['name'] = name;
    if ((double.tryParse(amount) ?? 0) != (double.tryParse(charge.amount) ?? 0)) changes['amount'] = amount;
    if (_frequency != charge.frequency) changes['frequency'] = _frequency.api;
    if (toIsoDate(_dueDate) != toIsoDate(charge.nextDueDate)) changes['next_due_date'] = toIsoDate(_dueDate);
    if (_categoryId != charge.category?.id) changes['category_id'] = _categoryId;
    if (description != (charge.description ?? '')) changes['description'] = description.isEmpty ? null : description;
    return changes;
  }

  Future<void> _save() async {
    final t = AppStrings.of(context);
    final valid = _formKey.currentState!.validate();
    if (_categoryId == null) setState(() => _categoryMissing = true);
    if (!valid || _categoryId == null) return;

    final name = _name.text.trim();
    final amount = normalizeAmount(_amount.text)!;
    final description = _description.text.trim();

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final actions = ref.read(recurringActionsProvider);
      final existing = widget.existing;
      if (existing == null) {
        await actions.create({
          'name': name,
          'amount': amount,
          'frequency': _frequency.api,
          'next_due_date': toIsoDate(_dueDate),
          'category_id': _categoryId,
          if (description.isNotEmpty) 'description': description,
        });
      } else {
        final changes = _changes(existing, name, amount, description);
        if (changes.isNotEmpty) await actions.update(existing.id, changes);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.chargeSaved)));
      context.pop();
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

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? t.editChargeTitle : t.newChargeTitle, style: theme.textTheme.titleLarge),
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
                    label: t.chargeNameLabel,
                    hint: t.chargeNameHint,
                    autofocus: !_isEdit,
                    inputFormatters: [LengthLimitingTextInputFormatter(60)],
                    validator: (value) => (value ?? '').trim().isEmpty ? t.chargeNameRequired : null,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _amount,
                    label: t.amountLabel,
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
                    key: FieldKeys.category,
                    label: t.categoryLabel,
                    value: _categoryName == null ? null : t.categoryName(_categoryCode, _categoryName!),
                    onTap: _pickCategory,
                    errorText: _categoryMissing ? t.categoryRequired : null,
                  ),
                  const SizedBox(height: 20),
                  Text(t.frequencyTitle, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final frequency in ChargeFrequency.values)
                        ChoiceChip(
                          label: Text(t.frequencyLabel(frequency.api)),
                          selected: _frequency == frequency,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _frequency = frequency),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  PickerField(
                    label: t.nextDueLabel,
                    value: formatDate(_dueDate, locale),
                    icon: Icons.calendar_today_outlined,
                    onTap: _pickDate,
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
