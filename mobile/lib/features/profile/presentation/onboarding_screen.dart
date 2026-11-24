import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/primary_button.dart';
import '../application/profile_controller.dart';
import 'income_questions.dart';

const _situations = <(String, IconData)>[
  ('STUDENT', Icons.school_outlined),
  ('EMPLOYEE', Icons.work_outline),
  ('ENTREPRENEUR', Icons.storefront_outlined),
  ('FREELANCE', Icons.laptop_outlined),
  ('UNEMPLOYED', Icons.hourglass_empty),
  ('OTHER', Icons.more_horiz),
];

/// Première configuration en quatre étapes : situation, solde de départ, revenus (questions adaptées à la situation,
/// facultatives, cahier §3.2), prochain revenu.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _totalSteps = 4;
  static const _incomeStep = 2;

  int _step = 0;
  String? _situation;
  final _amount = TextEditingController();
  DateTime _balanceDate = today();
  DateTime? _nextIncome;
  late final IncomeAnswers _income;
  String? _incomeAmountError;
  String? _amountError;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Reprend les valeurs déjà enregistrées si l'utilisateur avait commencé la configuration.
    final profile = ref.read(profileControllerProvider).value;
    if (profile != null) {
      _situation = profile.situation;
      if (profile.openingBalance != null) {
        _amount.text = profile.openingBalance!.replaceFirst(RegExp(r'\.0+$'), '');
      }
      _balanceDate = profile.openingBalanceDate ?? _balanceDate;
      _nextIncome = profile.nextIncomeDate;
    }
    _income = IncomeAnswers.fromProfile(profile);
  }

  @override
  void dispose() {
    _income.dispose();
    _amount.dispose();
    super.dispose();
  }

  bool get _canContinue => _step != 0 || _situation != null;

  Future<void> _next() async {
    final t = AppStrings.of(context);
    FocusScope.of(context).unfocus();

    if (_step == 1 && normalizeAmount(_amount.text) == null) {
      setState(() => _amountError = t.amountInvalid);
      return;
    }
    if (_step == _incomeStep && !_income.amountIsValid) {
      setState(() => _incomeAmountError = t.amountInvalid);
      return;
    }
    // En arrivant sur les revenus, le rythme proposé suit la situation choisie (s'il n'a pas déjà été choisi).
    if (_step == 0 && _income.frequency == null) _income.frequency = defaultFrequencyFor(_situation);
    if (_step < _totalSteps - 1) {
      setState(() {
        _step++;
        _amountError = null;
        _error = null;
      });
      return;
    }
    await _finish(t);
  }

  Future<void> _finish(AppStrings t) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileControllerProvider.notifier).save({
        'situation': _situation,
        'opening_balance': normalizeAmount(_amount.text),
        'opening_balance_date': toIsoDate(_balanceDate),
        'next_income_date': _nextIncome == null ? null : toIsoDate(_nextIncome!),
        ..._income.toChanges(),
      });
      // Succès : le routeur détecte « onboarding terminé » et ouvre l'accueil.
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.apiError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setLanguage(String language) async {
    try {
      await ref.read(profileControllerProvider.notifier).save({'language': language});
    } on ApiException {
      // La langue n'est pas critique : on ignore l'échec silencieusement.
    }
  }

  Future<void> _pickBalanceDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _balanceDate,
      firstDate: DateTime(2000),
      lastDate: today(),
    );
    if (picked != null) setState(() => _balanceDate = picked);
  }

  Future<void> _pickNextIncome() async {
    final start = today();
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextIncome ?? start.add(const Duration(days: 7)),
      firstDate: start,
      lastDate: start.add(const Duration(days: 400)),
    );
    if (picked != null) setState(() => _nextIncome = picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final language = ref.watch(profileControllerProvider.select((p) => p.value?.language)) ?? 'fr';

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step--);
      },
      child: Scaffold(
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        for (var i = 0; i < _totalSteps; i++)
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              height: 6,
                              margin: EdgeInsets.only(right: i == _totalSteps - 1 ? 0 : 6),
                              decoration: BoxDecoration(
                                color: i <= _step ? scheme.primary : scheme.outline,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.stepLabel(_step + 1, _totalSteps),
                            style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'fr', label: Text('FR')),
                            ButtonSegment(value: 'en', label: Text('EN')),
                          ],
                          selected: {language},
                          showSelectedIcon: false,
                          style: const ButtonStyle(visualDensity: VisualDensity.compact),
                          onSelectionChanged: (selection) => _setLanguage(selection.first),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Expanded(
                      child: SingleChildScrollView(
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: KeyedSubtree(
                            key: ValueKey(_step),
                            child: switch (_step) {
                              0 => _situationStep(t, theme),
                              1 => _balanceStep(t, theme),
                              _incomeStep => _incomeQuestionsStep(t, theme),
                              _ => _nextIncomeStep(t, theme),
                            },
                          ),
                        ),
                      ),
                    ),
                    if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 12)],
                    Row(
                      children: [
                        if (_step > 0) ...[
                          OutlinedButton(
                            onPressed: _saving ? null : () => setState(() => _step--),
                            child: Text(t.back),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: PrimaryButton(
                            label: _step == _totalSteps - 1 ? t.finish : t.next,
                            loading: _saving,
                            onPressed: _canContinue ? _next : null,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData theme, String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(subtitle, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _situationStep(AppStrings t, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(theme, t.situationTitle, t.situationSubtitle),
        for (final (code, icon) in _situations) ...[
          _ChoiceTile(
            icon: icon,
            label: t.situationLabel(code),
            selected: _situation == code,
            onTap: () => setState(() => _situation = code),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _balanceStep(AppStrings t, ThemeData theme) {
    final profile = ref.watch(profileControllerProvider).value;
    final currency = currencyLabel(profile?.currency ?? 'XAF');
    final locale = Localizations.localeOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(theme, t.balanceTitle, t.balanceSubtitle),
        AppTextField(
          controller: _amount,
          label: t.balanceLabel,
          suffixText: currency,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]'))],
          style: theme.textTheme.headlineSmall,
          errorText: _amountError,
          onChanged: (_) {
            if (_amountError != null) setState(() => _amountError = null);
          },
        ),
        const SizedBox(height: 14),
        _DateTile(
          label: t.balanceDateLabel,
          value: formatDate(_balanceDate, locale),
          onTap: _pickBalanceDate,
        ),
      ],
    );
  }

  Widget _incomeQuestionsStep(AppStrings t, ThemeData theme) {
    final currency = ref.watch(profileControllerProvider).value?.currency ?? 'XAF';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(theme, t.incomeStepTitle(_situation), t.incomeStepSubtitle),
        IncomeQuestions(
          answers: _income,
          situation: _situation,
          currency: currency,
          amountError: _incomeAmountError,
          onChanged: () => setState(() => _incomeAmountError = null),
        ),
      ],
    );
  }

  Widget _nextIncomeStep(AppStrings t, ThemeData theme) {
    final locale = Localizations.localeOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(theme, t.incomeTitle, t.incomeSubtitle),
        _DateTile(
          label: t.pickDate,
          value: _nextIncome == null ? '—' : formatDate(_nextIncome!, locale),
          onTap: _pickNextIncome,
        ),
        const SizedBox(height: 8),
        if (_nextIncome != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _nextIncome = null),
              child: Text(t.noIncomeDate),
            ),
          ),
      ],
    );
  }
}

/// Choix unique : la bordure et la couleur de fond changent, et l'état est annoncé aux lecteurs d'écran.
class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? scheme.primary : scheme.outline, width: selected ? 2 : 1),
          ),
          child: Row(
            children: [
              Icon(icon, color: selected ? scheme.primary : scheme.onSurfaceVariant),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (selected) Icon(Icons.check_circle_rounded, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({required this.label, required this.value, required this.onTap});

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outline),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today_outlined, color: scheme.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 2),
                  Text(value, style: theme.textTheme.titleMedium),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
