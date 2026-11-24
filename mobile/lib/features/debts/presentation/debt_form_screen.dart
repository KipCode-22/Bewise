import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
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

/// Ce que reçoit le formulaire de création.
class DebtFormArgs {
  const DebtFormArgs({
    this.direction = DebtDirection.owed,
    this.fromQuestion = false,
    this.note,
    this.principal,
    this.installments,
    this.frequency = 'MONTHLY',
    this.rate,
    this.firstDue,
  });

  final DebtDirection direction;

  /// Ouvert depuis « Avez-vous des emprunts en cours ? » : enregistrer y répond.
  final bool fromQuestion;

  // Valeurs proposées (ex. un achat en plusieurs fois simulé). Rien n'est envoyé avant « Enregistrer ».
  final String? note;
  final String? principal;
  final int? installments;
  final String frequency;
  final String? rate;
  final DateTime? firstDue;
}

final _amountFormatter = FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]'));

/// "12,5" -> "12.5". Null si invalide (0 à 300 %, 3 décimales au plus). Le taux reste du texte.
String? normalizeRate(String raw) {
  final cleaned = raw.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,3}(\.\d{1,3})?$').hasMatch(cleaned)) return null;
  return (double.tryParse(cleaned) ?? 999) <= 300 ? cleaned : null;
}

String _plain(String amount) => amount.replaceFirst(RegExp(r'\.0+$'), '');

/// "12.500" -> "12.5", "10.000" -> "10" : zéros inutiles retirés pour la saisie (le texte reste exact).
String trimDecimals(String value) {
  if (!value.contains('.')) return value;
  final trimmed = value.replaceFirst(RegExp(r'0+$'), '');
  return trimmed.endsWith('.') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
}

class _ManualRow {
  _ManualRow({this.date, String amount = ''}) : amount = TextEditingController(text: amount);

  DateTime? date;
  final TextEditingController amount;
}

/// Création et modification d'une dette ou d'une créance.
///
/// En modification : seuls les champs changés sont envoyés (PATCH). Le mode de remboursement et l'échéancier ne
/// sont renvoyés (PUT /schedule) que si l'utilisateur y a touché ; les remboursements déjà faits sont alors répartis
/// sur le nouvel échéancier par le serveur.
class DebtFormScreen extends ConsumerStatefulWidget {
  const DebtFormScreen({super.key, this.args = const DebtFormArgs(), this.existing});

  final DebtFormArgs args;
  final Debt? existing;

  @override
  ConsumerState<DebtFormScreen> createState() => _DebtFormScreenState();
}

class _DebtFormScreenState extends ConsumerState<DebtFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _counterparty = TextEditingController();
  final _principal = TextEditingController();
  final _rate = TextEditingController();
  final _repaidBefore = TextEditingController();
  final _note = TextEditingController();
  final _count = TextEditingController(text: '3');
  final _installmentAmount = TextEditingController();
  final List<_ManualRow> _rows = [];

  /// Générée UNE fois à l'ouverture : un nouvel appui après une coupure réseau ne crée pas de doublon.
  final _idempotencyKey = newIdempotencyKey();

  late DebtDirection _direction;
  CounterpartyType _type = CounterpartyType.individual;
  DateTime _borrowedOn = today();
  RepaymentMode _mode = RepaymentMode.lumpSum;
  DateTime? _dueDate;
  bool _ongoing = false;
  bool _generate = true;
  String _frequency = 'MONTHLY';
  late DateTime _firstDue = today().add(const Duration(days: 30));
  bool _scheduleTouched = false;

  bool _saving = false;
  String? _error;
  String? _dueError;
  String? _rowsError;

  bool get _isEdit => widget.existing != null;
  bool get _lent => _direction == DebtDirection.lent;

  @override
  void initState() {
    super.initState();
    _direction = widget.args.direction;
    final debt = widget.existing;
    if (debt == null) {
      final args = widget.args;
      _note.text = args.note ?? '';
      _principal.text = _plain(args.principal ?? '');
      _rate.text = args.rate == null ? '' : trimDecimals(args.rate!);
      if (args.installments != null) {
        _mode = RepaymentMode.installments;
        _count.text = '${args.installments}';
        _frequency = args.frequency;
        if (args.firstDue != null) _firstDue = args.firstDue!;
      }
      return;
    }
    _direction = debt.direction;
    _counterparty.text = debt.counterparty;
    _type = debt.counterpartyType;
    _principal.text = _plain(debt.principal);
    _borrowedOn = DateTime(debt.borrowedOn.year, debt.borrowedOn.month, debt.borrowedOn.day);
    _rate.text = debt.interestRatePct == null ? '' : trimDecimals(debt.interestRatePct!);
    _note.text = debt.note ?? '';
    _mode = debt.repaymentMode;
    _dueDate = debt.dueDate;
    _ongoing = debt.wasOngoing;
    _repaidBefore.text = debt.wasOngoing ? _plain(debt.repaidBeforeTracking) : '';
    if (debt.repaymentMode == RepaymentMode.installments) {
      // On montre l'échéancier actuel : modifiable ligne par ligne.
      _generate = false;
      for (final item in debt.schedule) {
        _rows.add(_ManualRow(date: item.dueDate, amount: _plain(item.amount)));
      }
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _counterparty,
      _principal,
      _rate,
      _repaidBefore,
      _note,
      _count,
      _installmentAmount,
      for (final row in _rows) row.amount,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _touchSchedule(VoidCallback change) => setState(() {
        change();
        _scheduleTouched = true;
        _dueError = null;
        _rowsError = null;
      });

  Future<DateTime?> _pick(DateTime initial, DateTime first, DateTime last) async {
    final start = initial.isBefore(first) ? first : (initial.isAfter(last) ? last : initial);
    final picked = await showDatePicker(context: context, initialDate: start, firstDate: first, lastDate: last);
    return picked == null ? null : DateTime(picked.year, picked.month, picked.day);
  }

  DateTime get _farFuture {
    final now = today();
    return DateTime(now.year + 50, now.month, now.day);
  }

  Future<void> _pickBorrowedOn() async {
    final picked = await _pick(_borrowedOn, DateTime(1980), today());
    if (picked != null && mounted) setState(() => _borrowedOn = picked);
  }

  Future<void> _pickDueDate() async {
    final picked = await _pick(_dueDate ?? today().add(const Duration(days: 30)), _borrowedOn, _farFuture);
    if (picked != null && mounted) _touchSchedule(() => _dueDate = picked);
  }

  Future<void> _pickFirstDue() async {
    final picked = await _pick(_firstDue, _borrowedOn, _farFuture);
    if (picked != null && mounted) _touchSchedule(() => _firstDue = picked);
  }

  Future<void> _pickRowDate(_ManualRow row) async {
    final picked = await _pick(row.date ?? today().add(const Duration(days: 30)), _borrowedOn, _farFuture);
    if (picked != null && mounted) _touchSchedule(() => row.date = picked);
  }

  /// L'échéancier à envoyer, ou null s'il est incomplet (le message d'erreur est alors affiché).
  Map<String, dynamic>? _schedule(AppStrings t) {
    if (_generate) {
      return {
        'generate': {
          'count': int.parse(_count.text.trim()),
          'frequency': _frequency,
          'first_due_date': toIsoDate(_firstDue),
          'installment_amount': ?normalizeAmount(_installmentAmount.text),
        },
      };
    }
    if (_rows.isEmpty) {
      setState(() => _rowsError = t.installmentsRequired);
      return null;
    }
    final items = <Map<String, dynamic>>[];
    for (final row in _rows) {
      final amount = normalizeAmount(row.amount.text);
      if (row.date == null || amount == null || (double.tryParse(amount) ?? 0) <= 0) {
        setState(() => _rowsError = t.installmentsRequired);
        return null;
      }
      items.add({'due_date': toIsoDate(row.date!), 'amount': amount});
    }
    return {'installments': items};
  }

  /// Mode, date limite et échéancier, tels que le serveur les attend (création et PUT /schedule).
  Map<String, dynamic>? _repayment(AppStrings t) {
    final body = <String, dynamic>{'repayment_mode': _mode.api};
    switch (_mode) {
      case RepaymentMode.lumpSum:
        if (_dueDate == null) {
          setState(() => _dueError = t.dueDateRequired);
          return null;
        }
        body['due_date'] = toIsoDate(_dueDate!);
      case RepaymentMode.flexible:
        if (_dueDate != null) body['due_date'] = toIsoDate(_dueDate!);
      case RepaymentMode.installments:
        final schedule = _schedule(t);
        if (schedule == null) return null;
        body['schedule'] = schedule;
    }
    return body;
  }

  bool _sameDay(DateTime? a, DateTime? b) =>
      (a == null && b == null) || (a != null && b != null && toIsoDate(a) == toIsoDate(b));

  bool _sameAmount(String? a, String? b) => (double.tryParse(a ?? '') ?? 0) == (double.tryParse(b ?? '') ?? 0);

  Future<void> _save() async {
    final t = AppStrings.of(context);
    setState(() {
      _error = null;
      _dueError = null;
      _rowsError = null;
    });
    final valid = _formKey.currentState!.validate();
    final repayment = _repayment(t);
    if (!valid || repayment == null) return;

    final counterparty = _counterparty.text.trim();
    final principal = normalizeAmount(_principal.text)!;
    final rate = _rate.text.trim().isEmpty ? null : normalizeRate(_rate.text);
    final repaidBefore = _ongoing ? (normalizeAmount(_repaidBefore.text) ?? '0') : '0';
    final note = _note.text.trim();

    setState(() => _saving = true);
    try {
      final actions = ref.read(debtActionsProvider);
      final existing = widget.existing;
      if (existing == null) {
        await actions.create({
          'direction': _direction.api,
          'counterparty': counterparty,
          'counterparty_type': _type.api,
          'principal': principal,
          'borrowed_on': toIsoDate(_borrowedOn),
          'interest_rate_pct': ?rate,
          if (_ongoing) 'repaid_before_tracking': repaidBefore,
          if (note.isNotEmpty) 'note': note,
          ...repayment,
        }, idempotencyKey: _idempotencyKey);
        if (widget.args.fromQuestion) {
          try {
            await actions.answerDebtsQuestion();
          } on ApiException {
            // Le serveur a déjà noté la réponse en enregistrant la dette : rien de grave.
          }
        }
      } else {
        final modeChanged = _mode != existing.repaymentMode;
        final changes = <String, dynamic>{
          if (counterparty != existing.counterparty) 'counterparty': counterparty,
          if (_type != existing.counterpartyType) 'counterparty_type': _type.api,
          if (!_sameAmount(principal, existing.principal)) 'principal': principal,
          if (!_sameDay(_borrowedOn, existing.borrowedOn)) 'borrowed_on': toIsoDate(_borrowedOn),
          if (!(rate == null && existing.interestRatePct == null) && !_sameAmount(rate, existing.interestRatePct))
            'interest_rate_pct': rate,
          if (!_sameAmount(repaidBefore, existing.repaidBeforeTracking)) 'repaid_before_tracking': repaidBefore,
          if (note != (existing.note ?? '')) 'note': note.isEmpty ? null : note,
          // Date limite seule (même mode, sans échéancier) : une simple modification suffit.
          if (!modeChanged &&
              _mode != RepaymentMode.installments &&
              !_sameDay(_dueDate, existing.dueDate))
            'due_date': _dueDate == null ? null : toIsoDate(_dueDate!),
        };
        if (changes.isNotEmpty) await actions.update(existing.id, changes);
        if (modeChanged || (_mode == RepaymentMode.installments && _scheduleTouched)) {
          await actions.replaceSchedule(existing.id, repayment);
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_lent ? t.loanSaved : t.debtSaved)));
      if (widget.args.fromQuestion) {
        // La réponse change le profil : le routeur reconstruit sa pile (l'écran de la question disparaît).
        // On va donc à l'accueil au lieu de revenir en arrière vers un écran qui n'existe plus.
        context.go(Routes.home);
      } else {
        context.pop();
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.debtError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _amountValidator(AppStrings t, String? value) {
    final normalized = normalizeAmount(value ?? '');
    if (normalized == null) return t.amountInvalid;
    if ((double.tryParse(normalized) ?? 0) <= 0) return t.amountPositive;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final currency = ref.watch(currencyProvider);
    final suffix = currencyLabel(currency);

    final title = _isEdit ? (_lent ? t.editLoanTitle : t.editDebtTitle) : (_lent ? t.newLoan : t.newDebt);

    Widget chips<T>(List<T> values, T selected, String Function(T) label, ValueChanged<T> onSelected) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final value in values)
              ChoiceChip(
                label: Text(label(value)),
                selected: value == selected,
                showCheckmark: false,
                onSelected: (_) => onSelected(value),
              ),
          ],
        );

    final schedule = <Widget>[];
    if (_mode == RepaymentMode.installments) {
      schedule
        ..add(const SizedBox(height: 16))
        ..add(
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(t.scheduleGenerate)),
              ButtonSegment(value: false, label: Text(t.scheduleManual)),
            ],
            selected: {_generate},
            showSelectedIcon: false,
            onSelectionChanged: (selection) => _touchSchedule(() => _generate = selection.first),
          ),
        )
        ..add(const SizedBox(height: 16));
      if (_generate) {
        schedule.addAll([
          AppTextField(
            key: FieldKeys.installmentCount,
            controller: _count,
            label: t.installmentCountLabel,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => _scheduleTouched = true,
            validator: (value) {
              final count = int.tryParse((value ?? '').trim());
              return count == null || count < 1 || count > 360 ? t.installmentCountInvalid : null;
            },
          ),
          const SizedBox(height: 12),
          chips<String>(
            const ['MONTHLY', 'WEEKLY'],
            _frequency,
            t.frequencyLabel,
            (value) => _touchSchedule(() => _frequency = value),
          ),
          const SizedBox(height: 12),
          PickerField(
            key: FieldKeys.firstDueDate,
            label: t.firstDueLabel,
            value: formatDate(_firstDue, locale),
            icon: Icons.calendar_today_outlined,
            onTap: _pickFirstDue,
          ),
          const SizedBox(height: 12),
          AppTextField(
            key: FieldKeys.installmentAmount,
            controller: _installmentAmount,
            label: t.installmentAmountLabel,
            hint: t.installmentAmountHint,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_amountFormatter],
            suffixText: suffix,
            onChanged: (_) => _scheduleTouched = true,
            validator: (value) =>
                (value ?? '').trim().isEmpty ? null : _amountValidator(t, value),
          ),
        ]);
      } else {
        for (var i = 0; i < _rows.length; i++) {
          final row = _rows[i];
          schedule.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: PickerField(
                      key: FieldKeys.manualDate(i),
                      label: t.dateLabel,
                      value: row.date == null ? null : formatDate(row.date!, locale),
                      icon: Icons.calendar_today_outlined,
                      onTap: () => _pickRowDate(row),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppTextField(
                      key: FieldKeys.manualAmount(i),
                      controller: row.amount,
                      label: t.amountLabel,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [_amountFormatter],
                      onChanged: (_) => _scheduleTouched = true,
                    ),
                  ),
                  IconButton(
                    tooltip: t.removeInstallment,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => _touchSchedule(() => _rows.removeAt(i).amount.dispose()),
                  ),
                ],
              ),
            ),
          );
        }
        schedule.add(
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _touchSchedule(() {
                final last = _rows.isEmpty ? null : _rows.last.date;
                _rows.add(_ManualRow(date: last == null ? null : DateTime(last.year, last.month + 1, last.day)));
              }),
              icon: const Icon(Icons.add_rounded),
              label: Text(t.addInstallment),
            ),
          ),
        );
        if (_rowsError != null) {
          schedule.add(Text(_rowsError!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.error)));
        }
      }
      if (_isEdit && _scheduleTouched) {
        schedule
          ..add(const SizedBox(height: 8))
          ..add(Text(
            t.scheduleChangeNote,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ));
      }
    } else {
      schedule
        ..add(const SizedBox(height: 16))
        ..add(
          PickerField(
            key: FieldKeys.debtDueDate,
            label: _mode == RepaymentMode.lumpSum ? t.dueDateLabel : t.dueDateOptionalLabel,
            value: _dueDate == null ? null : formatDate(_dueDate!, locale),
            icon: Icons.event_outlined,
            errorText: _dueError,
            onTap: _pickDueDate,
          ),
        );
      if (_mode == RepaymentMode.flexible && _dueDate != null) {
        schedule.add(
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _touchSchedule(() => _dueDate = null),
              child: Text(t.debtNoDeadline),
            ),
          ),
        );
      }
    }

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
                  if (!_isEdit) ...[
                    Text(t.debtDirectionTitle, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    SegmentedButton<DebtDirection>(
                      segments: [
                        ButtonSegment(value: DebtDirection.owed, label: Text(t.directionOwedOption)),
                        ButtonSegment(value: DebtDirection.lent, label: Text(t.directionLentOption)),
                      ],
                      selected: {_direction},
                      showSelectedIcon: false,
                      onSelectionChanged: (selection) => setState(() => _direction = selection.first),
                    ),
                    const SizedBox(height: 20),
                  ],
                  AppTextField(
                    key: FieldKeys.debtCounterparty,
                    controller: _counterparty,
                    label: _lent ? t.counterpartyLentLabel : t.counterpartyOwedLabel,
                    hint: t.counterpartyHint,
                    autofocus: !_isEdit,
                    inputFormatters: [LengthLimitingTextInputFormatter(60)],
                    validator: (value) => (value ?? '').trim().isEmpty ? t.counterpartyRequired : null,
                  ),
                  const SizedBox(height: 12),
                  chips<CounterpartyType>(
                    CounterpartyType.values,
                    _type,
                    (type) => t.counterpartyTypeLabel(type.api),
                    (type) => setState(() => _type = type),
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    key: FieldKeys.debtPrincipal,
                    controller: _principal,
                    label: _lent ? t.principalLentLabel : t.principalOwedLabel,
                    hint: '0',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [_amountFormatter],
                    suffixText: suffix,
                    validator: (value) => _amountValidator(t, value),
                  ),
                  const SizedBox(height: 16),
                  PickerField(
                    key: FieldKeys.debtBorrowedOn,
                    label: _lent ? t.lentOnLabel : t.borrowedOnLabel,
                    value: formatDate(_borrowedOn, locale),
                    icon: Icons.calendar_today_outlined,
                    onTap: _pickBorrowedOn,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    key: FieldKeys.debtRate,
                    controller: _rate,
                    label: t.rateLabel,
                    hint: t.rateHint,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    suffixText: '%',
                    validator: (value) =>
                        (value ?? '').trim().isEmpty || normalizeRate(value!) != null ? null : t.rateInvalid,
                  ),
                  const SizedBox(height: 20),
                  Text(t.repaymentModeTitle, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  chips<RepaymentMode>(
                    RepaymentMode.values,
                    _mode,
                    (mode) => t.repaymentModeLabel(mode.api),
                    (mode) => _touchSchedule(() => _mode = mode),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.repaymentModeHint(_mode.api),
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  ...schedule,
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _ongoing,
                    title: Text(t.ongoingTitle),
                    subtitle: Text(t.ongoingSubtitle),
                    onChanged: (value) => setState(() => _ongoing = value),
                  ),
                  if (_ongoing) ...[
                    const SizedBox(height: 8),
                    AppTextField(
                      key: FieldKeys.debtRepaidBefore,
                      controller: _repaidBefore,
                      label: t.repaidBeforeLabel,
                      hint: '0',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [_amountFormatter],
                      suffixText: suffix,
                      validator: (value) {
                        final normalized = normalizeAmount(value ?? '');
                        if (normalized == null) return t.amountInvalid;
                        final principal = double.tryParse(normalizeAmount(_principal.text) ?? '') ?? 0;
                        // Simple aide à la saisie : le serveur vérifie de toute façon.
                        return (double.tryParse(normalized) ?? 0) >= principal ? t.repaidBeforeTooMuch : null;
                      },
                    ),
                  ],
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _note,
                    label: t.contributionNoteLabel,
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
