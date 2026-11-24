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
import '../data/profile.dart';

const incomeFrequencies = ['MONTHLY', 'WEEKLY', 'DAILY', 'IRREGULAR', 'NONE'];

/// Sources proposées selon la situation (cahier §3.2) : un étudiant parle de bourse et d'aide familiale, un commerçant
/// de son activité.
List<String> incomeSourcesFor(String? situation) => switch (situation) {
      'EMPLOYEE' => const ['SALARY', 'SIDE_ACTIVITY', 'OTHER'],
      'STUDENT' => const ['SCHOLARSHIP', 'FAMILY_SUPPORT', 'SIDE_ACTIVITY', 'OTHER'],
      'ENTREPRENEUR' || 'FREELANCE' => const ['BUSINESS', 'SIDE_ACTIVITY', 'OTHER'],
      'UNEMPLOYED' => const ['FAMILY_SUPPORT', 'SIDE_ACTIVITY', 'OTHER'],
      _ => const ['SALARY', 'SCHOLARSHIP', 'FAMILY_SUPPORT', 'BUSINESS', 'SIDE_ACTIVITY', 'OTHER'],
    };

/// Rythme proposé par défaut selon la situation (l'utilisateur peut le changer).
String? defaultFrequencyFor(String? situation) => switch (situation) {
      'EMPLOYEE' || 'STUDENT' => 'MONTHLY',
      'ENTREPRENEUR' || 'FREELANCE' => 'IRREGULAR',
      'UNEMPLOYED' => 'NONE',
      _ => null,
    };

/// Réponses en cours de saisie. Le montant reste du texte.
class IncomeAnswers {
  IncomeAnswers({this.frequency, String amount = '', this.payday, List<String>? sources})
      : amount = TextEditingController(text: amount),
        sources = {...?sources};

  factory IncomeAnswers.fromProfile(Profile? profile) => IncomeAnswers(
        frequency: profile?.incomeFrequency ?? defaultFrequencyFor(profile?.situation),
        amount: (profile?.usualIncome ?? '').replaceFirst(RegExp(r'\.0+$'), ''),
        payday: profile?.payday,
        sources: profile?.incomeSources,
      );

  String? frequency;
  final TextEditingController amount;
  int? payday;
  final Set<String> sources;

  void dispose() => amount.dispose();

  /// Ce qu'on envoie au serveur (PATCH /profile/me). Un montant vide efface la valeur.
  Map<String, dynamic> toChanges() => {
        'income_frequency': frequency,
        'usual_income': amount.text.trim().isEmpty ? null : normalizeAmount(amount.text),
        'payday': frequency == 'MONTHLY' ? payday : null,
        'income_sources': sources.toList(),
      };

  bool get amountIsValid => amount.text.trim().isEmpty || normalizeAmount(amount.text) != null;
}

/// Questions de revenus, adaptées à la situation. Widget « contrôlé » : il modifie [answers] et prévient [onChanged].
class IncomeQuestions extends StatelessWidget {
  const IncomeQuestions({
    super.key,
    required this.answers,
    required this.situation,
    required this.currency,
    required this.onChanged,
    this.amountError,
  });

  final IncomeAnswers answers;
  final String? situation;
  final String currency;
  final VoidCallback onChanged;
  final String? amountError;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t.incomeFrequencyTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final code in incomeFrequencies)
              ChoiceChip(
                label: Text(t.incomeFrequencyLabel(code)),
                selected: answers.frequency == code,
                showCheckmark: false,
                onSelected: (_) {
                  answers.frequency = code;
                  onChanged();
                },
              ),
          ],
        ),
        if (answers.frequency != 'NONE') ...[
          const SizedBox(height: 16),
          AppTextField(
            controller: answers.amount,
            label: t.usualIncomeLabel(answers.frequency),
            hint: '0',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]'))],
            suffixText: currencyLabel(currency),
            errorText: amountError,
            onChanged: (_) => onChanged(),
          ),
        ],
        if (answers.frequency == 'MONTHLY') ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<int?>(
            initialValue: answers.payday,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: t.paydayLabel,
              filled: true,
              fillColor: scheme.surface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
            items: [
              DropdownMenuItem<int?>(value: null, child: Text(t.paydayNone)),
              for (var day = 1; day <= 31; day++) DropdownMenuItem<int?>(value: day, child: Text(t.paydayValue(day))),
            ],
            onChanged: (value) {
              answers.payday = value;
              onChanged();
            },
          ),
        ],
        const SizedBox(height: 16),
        Text(t.incomeSourcesTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final code in incomeSourcesFor(situation))
              FilterChip(
                label: Text(t.incomeSourceLabel(code)),
                selected: answers.sources.contains(code),
                onSelected: (selected) {
                  selected ? answers.sources.add(code) : answers.sources.remove(code);
                  onChanged();
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// Modifier ses réponses plus tard (Profil, écran « Mes revenus »).
Future<void> showIncomeQuestionsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _IncomeQuestionsSheet(messengerContext: context),
  );
}

class _IncomeQuestionsSheet extends ConsumerStatefulWidget {
  const _IncomeQuestionsSheet({required this.messengerContext});

  final BuildContext messengerContext;

  @override
  ConsumerState<_IncomeQuestionsSheet> createState() => _IncomeQuestionsSheetState();
}

class _IncomeQuestionsSheetState extends ConsumerState<_IncomeQuestionsSheet> {
  late final IncomeAnswers _answers = IncomeAnswers.fromProfile(ref.read(profileControllerProvider).value);
  bool _saving = false;
  String? _error;
  String? _amountError;

  @override
  void dispose() {
    _answers.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = AppStrings.of(context);
    if (!_answers.amountIsValid) {
      setState(() => _amountError = t.amountInvalid);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileControllerProvider.notifier).save(_answers.toChanges());
      if (!mounted) return;
      Navigator.of(context).pop();
      if (widget.messengerContext.mounted) {
        ScaffoldMessenger.of(widget.messengerContext).showSnackBar(SnackBar(content: Text(t.incomeSaved)));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.actionError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final profile = ref.watch(profileControllerProvider).value;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t.incomeStepTitle(profile?.situation), style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            IncomeQuestions(
              answers: _answers,
              situation: profile?.situation,
              currency: profile?.currency ?? 'XAF',
              amountError: _amountError,
              onChanged: () => setState(() => _amountError = null),
            ),
            const SizedBox(height: 20),
            if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 12)],
            PrimaryButton(label: t.save, loading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
