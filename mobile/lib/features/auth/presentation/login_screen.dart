import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/auth_scaffold.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/server_address_button.dart';
import '../../security/presentation/otp_field.dart';
import '../application/auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _otp = TextEditingController();
  bool _obscure = true;

  /// Le mot de passe est bon et le compte a la double authentification : on demande maintenant le code.
  bool _needsOtp = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _otp.dispose();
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
      await ref
          .read(authControllerProvider.notifier)
          .login(_email.text, _password.text, otp: _needsOtp ? _otp.text.trim() : null);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'OTP_REQUIRED') {
        setState(() => _needsOtp = true); // pas une erreur : l'étape suivante
        return;
      }
      setState(() {
        _error = t.apiError(e);
        if (e.code == 'OTP_INVALID') _otp.clear();
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    return AuthScaffold(
      title: t.loginTitle,
      subtitle: t.loginSubtitle,
      children: [
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 16)],
                if (_needsOtp) ...[
                  Text(t.otpHelp, style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 14),
                  OtpField(controller: _otp, onSubmitted: (_) => _submit()),
                  const SizedBox(height: 16),
                  PrimaryButton(label: t.verify, loading: _loading, onPressed: _submit),
                  TextButton(
                    onPressed: () => setState(() {
                      _needsOtp = false;
                      _error = null;
                      _otp.clear();
                      _password.clear();
                    }),
                    child: Text(t.otpCancel),
                  ),
                ] else ...[
                  AppTextField(
                    controller: _email,
                    label: t.email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return t.emailRequired;
                      return isValidEmail(v) ? null : t.emailInvalid;
                    },
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _password,
                    label: t.password,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _submit(),
                    validator: (v) => (v == null || v.isEmpty) ? t.passwordRequired : null,
                    suffix: IconButton(
                      tooltip: _obscure ? t.showPassword : t.hidePassword,
                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => context.go(Routes.forgotPassword),
                      child: Text(t.forgotPasswordLink),
                    ),
                  ),
                  const SizedBox(height: 8),
                  PrimaryButton(label: t.signIn, loading: _loading, onPressed: _submit),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(t.noAccount, style: TextStyle(color: scheme.onSurfaceVariant)),
            TextButton(onPressed: () => context.go(Routes.register), child: Text(t.createAccount)),
          ],
        ),
        const SizedBox(height: 8),
        const Center(child: ServerAddressButton()),
      ],
    );
  }
}
