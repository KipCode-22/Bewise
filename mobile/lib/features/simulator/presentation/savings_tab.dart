import 'dart:ui' show FontFeature;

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
import '../../transactions/application/transaction_providers.dart';
import '../../transactions/data/transaction.dart';
import '../data/simulation.dart';
import '../data/simulator_api.dart';
import 'purchase_result.dart' show simValue;

/// « Et si je réduisais de X % mes dépenses de cette catégorie ? » Une piste, jamais une injonction (cahier §5.3).
class SavingsTab extends ConsumerStatefulWidget {
  const SavingsTab({super.key});

  @override
  ConsumerState<SavingsTab> createState() => _SavingsTabState();
}

class _SavingsTabState extends ConsumerState<SavingsTab> with AutomaticKeepAliveClientMixin {
  final _formKey = GlobalKey<FormState>();
  final _purchase = TextEditingController();
  CategoryRef? _category;
  double _pct = 15;
  bool _loading = false;
  bool _categoryMissing = false;
  String? _error;
  SavingsScenario? _result;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _purchase.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final t = AppStrings.of(context);
    try {
      final categories = await ref.read(categoriesProvider(FlowType.expense).future);
      if (!mounted) return;
      final choice = await showCategoryPicker(context, categories: categories, selectedId: _category?.id);
      final category = choice?.category;
      if (category == null || !mounted) return;
      setState(() {
        _category = CategoryRef(id: category.id, code: category.code, name: category.name, isCommon: category.isCommon);
        _categoryMissing = false;
      });
    } on ApiException {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.categoriesError)));
    }
  }

  Future<void> _estimate() async {
    final t = AppStrings.of(context);
    FocusScope.of(context).unfocus();
    final valid = _formKey.currentState!.validate();
    if (_category == null) setState(() => _categoryMissing = true);
    if (!valid || _category == null) return;

    final purchase = normalizeAmount(_purchase.text);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref.read(simulatorApiProvider).savings({
        'category_id': _category!.id,
        'reduction_pct': _pct.round(),
        if (_purchase.text.trim().isNotEmpty) 'purchase_amount': purchase,
      });
      if (mounted) setState(() => _result = result);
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
    final currency = ref.watch(currencyProvider);
    final result = _result;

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
              Text(t.savingsIntro, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              PickerField(
                key: FieldKeys.savingsCategory,
                label: t.savingsCategoryLabel,
                value: _category == null ? null : t.categoryName(_category!.code, _category!.name),
                errorText: _categoryMissing ? t.categoryRequired : null,
                onTap: _pickCategory,
              ),
              const SizedBox(height: 16),
              Text(t.reductionLabel(_pct.round()), style: theme.textTheme.titleSmall),
              Slider(
                value: _pct,
                min: 5,
                max: 50,
                divisions: 9,
                label: '${_pct.round()} %',
                onChanged: (value) => setState(() => _pct = value),
              ),
              AppTextField(
                key: FieldKeys.savingsPurchase,
                controller: _purchase,
                label: t.savingsPurchaseLabel,
                hint: '0',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]'))],
                suffixText: currencyLabel(currency),
                validator: (value) {
                  if ((value ?? '').trim().isEmpty) return null;
                  final normalized = normalizeAmount(value!);
                  if (normalized == null) return t.amountInvalid;
                  return (double.tryParse(normalized) ?? 0) <= 0 ? t.amountPositive : null;
                },
              ),
              const SizedBox(height: 16),
              if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 12)],
              PrimaryButton(label: t.estimateAction, loading: _loading, onPressed: _estimate),
              if (result != null) ...[
                const SizedBox(height: 24),
                _SavingsResult(result: result),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SavingsResult extends StatelessWidget {
  const _SavingsResult({required this.result});

  final SavingsScenario result;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = result.currency;
    String money(String? value) => formatMoney(value, currency, locale);
    final saving = double.tryParse(result.monthlySaving) ?? 0;

    final lines = <Widget>[];
    if (!result.sufficientHistory) {
      lines.add(Text(t.savingsHistoryShort(result.historyDays), style: theme.textTheme.bodyLarge));
    } else if (saving <= 0) {
      lines.add(Text(t.savingsNoSaving, style: theme.textTheme.bodyLarge));
    } else {
      lines
        ..add(Text(
          t.savingsMonthlyAverage(money(result.monthlyAverage), result.windowDays),
          style: theme.textTheme.bodyMedium,
        ))
        ..add(const SizedBox(height: 6))
        ..add(Text(
          t.savingsMonthlySaving(result.reductionPct, money(result.monthlySaving)),
          style: theme.textTheme.titleMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ));
      for (final goal in result.goals) {
        lines.add(Text(t.savingsGoalMonths(goal.name, goal.months), style: theme.textTheme.bodyMedium));
      }
      if (result.purchaseMonths != null) {
        lines.add(Text(
          t.savingsPurchaseMonths(money(result.purchaseAmount), result.purchaseMonths!),
          style: theme.textTheme.bodyMedium,
        ));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.categoryName(result.category.code, result.category.name), style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              ...lines,
            ],
          ),
        ),
        if (result.essential) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(16)),
            child: Text(
              t.savingsEssentialNote,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSecondaryContainer),
            ),
          ),
        ],
        const SizedBox(height: 12),
        for (final h in result.hypotheses)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '• ${t.hypothesisText(h.code, simValue(h, currency, locale))}',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}
