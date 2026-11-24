import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/field_keys.dart';
import '../../../shared/widgets/picker_field.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../categories/application/categories_providers.dart';
import '../../categories/presentation/category_picker_sheet.dart';
import '../../debts/presentation/debt_form_screen.dart' show normalizeRate;
import '../../goals/application/goals_providers.dart';
import '../../transactions/application/transaction_providers.dart';
import '../../transactions/data/transaction.dart';
import '../data/simulation.dart';
import '../data/simulator_api.dart';
import 'purchase_result.dart';

final _amountFormatter = FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]'));

/// Une façon de payer, en cours de saisie.
class _OptionDraft {
  _OptionDraft(this.kind);

  PayKind kind;
  final count = TextEditingController(text: '3');
  final rate = TextEditingController();
  String frequency = 'MONTHLY';
  String? goalId;

  void dispose() {
    count.dispose();
    rate.dispose();
  }
}

/// « Et si j'achète ? » : le formulaire, puis le résultat en dessous.
class PurchaseTab extends ConsumerStatefulWidget {
  const PurchaseTab({super.key});

  @override
  ConsumerState<PurchaseTab> createState() => _PurchaseTabState();
}

class _PurchaseTabState extends ConsumerState<PurchaseTab> with AutomaticKeepAliveClientMixin {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final List<_OptionDraft> _options = [_OptionDraft(PayKind.cash)];
  final _resultKey = GlobalKey();

  CategoryRef? _category;
  bool? _essential; // null : beWise se fie à la catégorie
  DateTime _purchaseDate = today();
  DateTime? _deferredDate; // null : après le prochain revenu
  bool _loading = false;
  String? _error;
  PurchaseSimulation? _result;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    for (final option in _options) {
      option.dispose();
    }
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final t = AppStrings.of(context);
    try {
      final categories = await ref.read(categoriesProvider(FlowType.expense).future);
      if (!mounted) return;
      final choice = await showCategoryPicker(
        context,
        categories: categories,
        selectedId: _category?.id,
        noneLabel: t.noCategory,
      );
      if (choice == null || !mounted) return;
      final category = choice.category;
      setState(() => _category = category == null
          ? null
          : CategoryRef(id: category.id, code: category.code, name: category.name, isCommon: category.isCommon));
    } on ApiException {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.categoriesError)));
    }
  }

  Future<DateTime?> _pickDate(DateTime initial) async {
    final now = today();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: now,
      lastDate: DateTime(now.year + 2, now.month, now.day),
    );
    return picked == null ? null : DateTime(picked.year, picked.month, picked.day);
  }

  Map<String, dynamic> _optionBody(_OptionDraft option) => switch (option.kind) {
        PayKind.cash => {'kind': 'CASH'},
        PayKind.installments => {
            'kind': 'INSTALLMENTS',
            'count': int.parse(option.count.text.trim()),
            'frequency': option.frequency,
            if (option.rate.text.trim().isNotEmpty) 'interest_rate_pct': normalizeRate(option.rate.text),
          },
        PayKind.goal => {'kind': 'GOAL', 'goal_id': option.goalId},
      };

  Future<void> _simulate() async {
    final t = AppStrings.of(context);
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'amount': normalizeAmount(_amount.text)!,
      if (toIsoDate(_purchaseDate) != toIsoDate(today())) 'purchase_date': toIsoDate(_purchaseDate),
      if (_deferredDate != null) 'deferred_date': toIsoDate(_deferredDate!),
      if (_category != null) 'category_id': _category!.id,
      'essential': ?_essential,
      'options': [for (final option in _options) _optionBody(option)],
    };
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref.read(simulatorApiProvider).purchase(body);
      if (!mounted) return;
      setState(() => _result = result);
      // Le résultat s'affiche sous le formulaire : on le montre.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _resultKey.currentContext;
        if (target != null && target.mounted) {
          Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 300));
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.simError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = ref.watch(currencyProvider);
    final goals = (ref.watch(goalsProvider).value ?? const []).where((g) => !g.isArchived).toList();
    final result = _result;

    final optionWidgets = <Widget>[];
    for (var i = 0; i < _options.length; i++) {
      final option = _options[i];
      optionWidgets.add(
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 14),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final kind in PayKind.values)
                          ChoiceChip(
                            label: Text(t.payKindLabel(kind.api)),
                            selected: option.kind == kind,
                            showCheckmark: false,
                            onSelected: (_) => setState(() => option.kind = kind),
                          ),
                      ],
                    ),
                  ),
                  if (_options.length > 1)
                    IconButton(
                      tooltip: t.removePayOption,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() => _options.removeAt(i).dispose()),
                    ),
                ],
              ),
              if (option.kind == PayKind.installments) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: AppTextField(
                          key: FieldKeys.simCount(i),
                          controller: option.count,
                          label: t.installmentCountLabel,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          validator: (value) {
                            final count = int.tryParse((value ?? '').trim());
                            return count == null || count < 2 || count > 60 ? t.installmentCountInvalid : null;
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppTextField(
                          key: FieldKeys.simRate(i),
                          controller: option.rate,
                          label: t.rateLabel,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                          suffixText: '%',
                          validator: (value) =>
                              (value ?? '').trim().isEmpty || normalizeRate(value!) != null ? null : t.rateInvalid,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final frequency in const ['MONTHLY', 'WEEKLY'])
                      ChoiceChip(
                        label: Text(t.frequencyLabel(frequency)),
                        selected: option.frequency == frequency,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => option.frequency = frequency),
                      ),
                  ],
                ),
              ],
              if (option.kind == PayKind.goal) ...[
                const SizedBox(height: 12),
                if (goals.isEmpty)
                  Text(t.noActiveGoals, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant))
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: DropdownButtonFormField<String>(
                      key: FieldKeys.simGoal(i),
                      initialValue: option.goalId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: t.goalChoiceLabel,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      items: [
                        for (final goal in goals)
                          DropdownMenuItem(
                            value: goal.id,
                            child: Text(
                              '${goal.name} · ${formatMoney(goal.savedAmount, currency, locale)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      validator: (value) => value == null ? t.goalChoiceRequired : null,
                      onChanged: (value) => setState(() => option.goalId = value),
                    ),
                  ),
              ],
            ],
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Text(t.simIntro, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              AppTextField(
                key: FieldKeys.simName,
                controller: _name,
                label: t.purchaseNameLabel,
                hint: t.purchaseNameHint,
                inputFormatters: [LengthLimitingTextInputFormatter(60)],
                validator: (value) => (value ?? '').trim().isEmpty ? t.purchaseNameRequired : null,
              ),
              const SizedBox(height: 12),
              AppTextField(
                key: FieldKeys.simAmount,
                controller: _amount,
                label: t.amountLabel,
                hint: '0',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [_amountFormatter],
                suffixText: currencyLabel(currency),
                validator: (value) {
                  final normalized = normalizeAmount(value ?? '');
                  if (normalized == null) return t.amountInvalid;
                  return (double.tryParse(normalized) ?? 0) <= 0 ? t.amountPositive : null;
                },
              ),
              const SizedBox(height: 12),
              PickerField(
                key: FieldKeys.simCategory,
                label: t.categoryOptionalLabel,
                value: _category == null ? null : t.categoryName(_category!.code, _category!.name),
                onTap: _pickCategory,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: PickerField(
                      key: FieldKeys.simPurchaseDate,
                      label: t.purchaseDateLabel,
                      value: formatDate(_purchaseDate, locale),
                      icon: Icons.calendar_today_outlined,
                      onTap: () async {
                        final picked = await _pickDate(_purchaseDate);
                        if (picked != null && mounted) setState(() => _purchaseDate = picked);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PickerField(
                      key: FieldKeys.simDeferredDate,
                      label: t.deferredDateLabel,
                      value: _deferredDate == null ? t.deferredDefault : formatDate(_deferredDate!, locale),
                      icon: Icons.update_rounded,
                      onTap: () async {
                        final picked = await _pickDate(_deferredDate ?? today().add(const Duration(days: 30)));
                        if (picked != null && mounted) setState(() => _deferredDate = picked);
                      },
                    ),
                  ),
                ],
              ),
              if (_deferredDate != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _deferredDate = null),
                    child: Text(t.deferredDefault),
                  ),
                ),
              const SizedBox(height: 12),
              Text(t.essentialTitle, style: theme.textTheme.titleSmall),
              const SizedBox(height: 6),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: true, label: Text(t.essentialBadge)),
                  ButtonSegment(value: false, label: Text(t.optionalBadge)),
                ],
                selected: {?_essential},
                emptySelectionAllowed: true,
                showSelectedIcon: false,
                onSelectionChanged: (selection) => setState(() => _essential = selection.isEmpty ? null : selection.first),
              ),
              const SizedBox(height: 4),
              Text(t.essentialSubtitle, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              Text(t.payOptionsTitle, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              ...optionWidgets,
              if (_options.length < 3)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _options.add(_OptionDraft(PayKind.installments))),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(t.addPayOption),
                  ),
                ),
              const SizedBox(height: 12),
              if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 12)],
              PrimaryButton(label: t.simulateAction, loading: _loading, onPressed: _simulate),
              if (result != null) ...[
                const SizedBox(height: 24),
                PurchaseResultView(key: _resultKey, result: result),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
