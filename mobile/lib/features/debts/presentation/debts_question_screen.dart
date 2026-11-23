import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/primary_button.dart';
import '../application/debts_providers.dart';
import '../data/debt.dart';
import 'debt_form_screen.dart';
import 'debt_widgets.dart';

/// « Avez-vous des emprunts en cours ? » : posée une fois, juste après l'onboarding, et aussi aux comptes créés
/// avant l'étape 6. Le routeur affiche cet écran tant que la question n'a pas de réponse.
///
/// - Non : la réponse est enregistrée, le routeur ouvre l'accueil.
/// - Oui : le formulaire s'ouvre ; enregistrer la dette répond à la question.
class DebtsQuestionScreen extends ConsumerStatefulWidget {
  const DebtsQuestionScreen({super.key});

  @override
  ConsumerState<DebtsQuestionScreen> createState() => _DebtsQuestionScreenState();
}

class _DebtsQuestionScreenState extends ConsumerState<DebtsQuestionScreen> {
  bool _saving = false;
  String? _error;

  Future<void> _answerNo() async {
    final t = AppStrings.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(debtActionsProvider).answerDebtsQuestion();
      // Succès : le routeur voit la réponse et ouvre l'accueil.
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.apiError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: CounterpartyAvatar(type: CounterpartyType.bank, lent: false),
                  ),
                  const SizedBox(height: 20),
                  Text(t.debtsQuestionTitle, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(t.debtsQuestionBody, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 12),
                  Text(t.debtsQuestionLater, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  const Spacer(),
                  if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 12)],
                  PrimaryButton(
                    label: t.debtsQuestionYes,
                    onPressed: _saving
                        ? null
                        : () => context.push(Routes.debtNew, extra: const DebtFormArgs(fromQuestion: true)),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _saving ? null : _answerNo,
                    child: Text(t.debtsQuestionNo),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
