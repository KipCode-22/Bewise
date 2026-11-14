import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/auth_scaffold.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/primary_button.dart';
import '../application/auth_controller.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    final t = AppStrings.of(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).register(_email.text, _password.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.apiError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    return AuthScaffold(
      title: t.registerTitle,
      subtitle: t.registerSubtitle,
      children: [
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 16)],
                AppTextField(
                  controller: _email,
                  label: t.email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newUsername, AutofillHints.email],
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return t.emailRequired;
                    return isValidEmail(v) ? null : t.emailInvalid;
                  },
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _password,
                  label: t.password,
                  hint: t.passwordHint,
                  obscureText: _obscure,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  onChanged: (_) => setState(() {}),
                  validator: (v) {
                    if (v == null || v.isEmpty) return t.passwordRequired;
                    return v.length < 8 ? t.passwordTooShort : null;
                  },
                  suffix: IconButton(
                    tooltip: _obscure ? t.showPassword : t.hidePassword,
                    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                const SizedBox(height: 10),
                _StrengthMeter(password: _password.text),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _confirm,
                  label: t.confirmPassword,
                  obscureText: _obscure,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  validator: (v) => v == _password.text ? null : t.passwordsDontMatch,
                ),
                const SizedBox(height: 24),
                PrimaryButton(label: t.createAccount, loading: _loading, onPressed: _submit),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(t.haveAccount, style: TextStyle(color: scheme.onSurfaceVariant)),
            TextButton(onPressed: () => context.go(Routes.login), child: Text(t.signIn)),
          ],
        ),
      ],
    );
  }
}

/// Jauge de robustesse en trois segments : retour immédiat, sans bloquer l'inscription.
class _StrengthMeter extends StatelessWidget {
  const _StrengthMeter({required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    if (password.isEmpty) return const SizedBox(height: 18);

    final score = passwordScore(password);
    final level = score <= 1 ? 1 : (score == 2 ? 2 : 3);
    final color = level == 1 ? AppColors.expense : (level == 2 ? scheme.secondary : AppColors.income);
    final label = level == 1 ? t.strengthWeak : (level == 2 ? t.strengthMedium : t.strengthStrong);

    return Row(
      children: [
        for (var i = 1; i <= 3; i++)
          Expanded(
            child: Container(
              height: 5,
              margin: EdgeInsets.only(right: i == 3 ? 0 : 6),
              decoration: BoxDecoration(
                color: i <= level ? color : scheme.outline,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        const SizedBox(width: 12),
        SizedBox(
          width: 56,
          child: Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
        ),
      ],
    );
  }
}
