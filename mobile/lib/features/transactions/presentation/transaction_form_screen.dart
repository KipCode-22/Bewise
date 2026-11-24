import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/idempotency.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/field_keys.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/category_icon.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/picker_field.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../categories/application/categories_providers.dart';
import '../../categories/presentation/category_picker_sheet.dart';
import '../application/transaction_providers.dart';
import '../data/transaction.dart';
import 'delete_transaction.dart';

/// Formulaire d'une dépense ou d'un revenu, en création ou en modification.
///
/// Création : une clé d'idempotence est générée UNE fois à l'ouverture et réutilisée à chaque essai.
/// Si le réseau coupe après l'envoi, un nouvel appui sur « Enregistrer » ne crée donc pas de doublon.
/// Modification : seuls les champs réellement changés sont envoyés (PATCH).
/// Valeurs proposées à l'ouverture d'un NOUVEAU formulaire (ex. depuis le simulateur). Rien n'est envoyé tant que
/// l'utilisateur n'a pas appuyé sur « Enregistrer ».
class TransactionDraft {
  const TransactionDraft({required this.type, this.amount, this.description, this.category, this.date});

  final FlowType type;
  final String? amount;
  final String? description;
  final CategoryRef? category;
  final DateTime? date;
}

class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({super.key, required this.type, this.existing, this.draft});

  final FlowType type;
  final Transaction? existing;
  final TransactionDraft? draft;

  @override
  ConsumerState<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  final _source = TextEditingController();
  final _idempotencyKey = newIdempotencyKey();

  String? _categoryId;
  String? _categoryCode;
  String? _categoryName;
  DateTime _date = today();
  PaymentMethod? _payment;
  bool _expected = false;
  bool _saving = false;
  bool _categoryMissing = false;
  String? _error;

  bool get _isEdit => widget.existing != null;
  bool get _isExpense => widget.type == FlowType.expense;

  @override
  void initState() {
    super.initState();
    final tx = widget.existing;
    if (tx != null) {
      _amount.text = tx.amount.replaceFirst(RegExp(r'\.0+$'), '');
      _description.text = tx.description ?? '';
      _source.text = tx.source ?? '';
      _categoryId = tx.category?.id;
      _categoryCode = tx.category?.code;
      _categoryName = tx.category?.name;
      _date = DateTime(tx.occurredOn.year, tx.occurredOn.month, tx.occurredOn.day);
      _payment = tx.paymentMethod;
      _expected = tx.isExpected;
      return;
    }
    final draft = widget.draft;
    if (draft != null) {
      _amount.text = (draft.amount ?? '').replaceFirst(RegExp(r'\.0+$'), '');
      _description.text = draft.description ?? '';
      _categoryId = draft.category?.id;
      _categoryCode = draft.category?.code;
      _categoryName = draft.category?.name;
      final date = draft.date;
      if (date != null && !date.isAfter(today())) _date = DateTime(date.year, date.month, date.day);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    _source.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final t = AppStrings.of(context);
    try {
      final categories = await ref.read(categoriesProvider(widget.type).future);
      if (!mounted) return;
      final choice = await showCategoryPicker(
        context,
        categories: categories,
        selectedId: _categoryId,
        noneLabel: _isExpense ? null : t.noCategory, // une dépense doit avoir une catégorie
      );
      if (choice == null || !mounted) return;
      final category = choice.category;
      setState(() {
        _categoryId = category?.id;
        _categoryCode = category?.code;
        _categoryName = category?.name;
        _categoryMissing = false;
      });
    } on ApiException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.categoriesError)));
    }
  }

  Future<void> _pickDate() async {
    final now = today();
    // Une opération confirmée ne peut pas être datée dans le futur ; un revenu attendu, si.
    final allowFuture = !_isExpense && _expected;
    final last = allowFuture ? DateTime(now.year + 2, now.month, now.day) : now;
    final first = DateTime(_date.year < now.year - 5 ? _date.year : now.year - 5, 1, 1);
    final initial = _date.isAfter(last) ? last : _date;
    final picked = await showDatePicker(context: context, initialDate: initial, firstDate: first, lastDate: last);
    if (picked != null && mounted) setState(() => _date = DateTime(picked.year, picked.month, picked.day));
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// Champs modifiés par rapport à l'opération d'origine (valeur null = effacer côté serveur).
  Map<String, dynamic> _changes(Transaction tx, String amount, String description, String source) {
    final changes = <String, dynamic>{};
    if ((double.tryParse(amount) ?? 0) != (double.tryParse(tx.amount) ?? 0)) changes['amount'] = amount;
    if (!_sameDay(_date, tx.occurredOn)) changes['occurred_on'] = toIsoDate(_date);
    if (_categoryId != tx.category?.id) changes['category_id'] = _categoryId;
    if (description != (tx.description ?? '')) changes['description'] = description.isEmpty ? null : description;
    if (_isExpense) {
      if (_payment != tx.paymentMethod) changes['payment_method'] = _payment?.api;
    } else {
      if (source != (tx.source ?? '')) changes['source'] = source.isEmpty ? null : source;
      final status = _expected ? TxStatus.expected : TxStatus.confirmed;
      if (status != tx.status) changes['status'] = status.api;
    }
    return changes;
  }

  Future<void> _save() async {
    final t = AppStrings.of(context);
    final valid = _formKey.currentState!.validate();
    final categoryMissing = _isExpense && _categoryId == null;
    if (categoryMissing) setState(() => _categoryMissing = true);
    if (!valid || categoryMissing) return;

    final amount = normalizeAmount(_amount.text)!;
    final description = _description.text.trim();
    final source = _source.text.trim();

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final actions = ref.read(transactionActionsProvider);
      final existing = widget.existing;
      if (existing == null) {
        await actions.create(
          {
            'type': widget.type.api,
            'amount': amount,
            'occurred_on': toIsoDate(_date),
            if (_categoryId != null) 'category_id': _categoryId,
            if (description.isNotEmpty) 'description': description,
            if (!_isExpense && source.isNotEmpty) 'source': source,
            if (_isExpense && _payment != null) 'payment_method': _payment!.api,
            if (!_isExpense && _expected) 'status': TxStatus.expected.api,
          },
          idempotencyKey: _idempotencyKey,
        );
      } else {
        final changes = _changes(existing, amount, description, source);
        if (changes.isNotEmpty) await actions.update(existing.id, changes);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.savedMessage)));
      context.pop();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.transactionError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final deleted = await confirmAndDeleteTransaction(context, ref, widget.existing!.id);
    if (deleted && mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = ref.watch(currencyProvider);

    final title = _isExpense
        ? (_isEdit ? t.editExpenseTitle : t.newExpenseTitle)
        : (_isEdit ? t.editIncomeTitle : t.newIncomeTitle);

    return Scaffold(
      appBar: AppBar(
        title: Text(title, style: theme.textTheme.titleLarge),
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
                    controller: _amount,
                    label: t.amountLabel,
                    hint: '0',
                    autofocus: !_isEdit,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]'))],
                    suffixText: currencyLabel(currency),
                    style: theme.textTheme.headlineSmall?.copyWith(color: flowColor(context, widget.type)),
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
                  const SizedBox(height: 16),
                  PickerField(
                    label: t.dateLabel,
                    value: formatDate(_date, locale),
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
                  if (_isExpense) ...[
                    const SizedBox(height: 20),
                    Text(t.paymentMethodLabel, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(t.paymentNone),
                          selected: _payment == null,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _payment = null),
                        ),
                        for (final method in PaymentMethod.values)
                          ChoiceChip(
                            label: Text(t.paymentLabel(method.api)),
                            selected: _payment == method,
                            showCheckmark: false,
                            onSelected: (_) => setState(() => _payment = method),
                          ),
                      ],
                    ),
                  ] else ...[
                    const SizedBox(height: 16),
                    AppTextField(
                      controller: _source,
                      label: t.sourceLabel,
                      hint: t.sourceHint,
                      inputFormatters: [LengthLimitingTextInputFormatter(100)],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _expected,
                      title: Text(t.expectedTitle),
                      subtitle: Text(
                        t.expectedSubtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      onChanged: (value) => setState(() {
                        _expected = value;
                        if (!value && _date.isAfter(today())) _date = today();
                      }),
                    ),
                  ],
                  const SizedBox(height: 24),
                  if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 16)],
                  PrimaryButton(label: t.save, loading: _saving, onPressed: _save),
                  if (_isEdit) ...[
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton.icon(
                        onPressed: _saving ? null : _delete,
                        icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
                        label: Text(t.delete, style: TextStyle(color: scheme.error)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
