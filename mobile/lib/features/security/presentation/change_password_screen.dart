import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/data/auth_api.dart';

/// Profil > Mot de passe. Deux façons de prouver qu'on est le titulaire du compte :
///   - le mot de passe actuel ;
///   - s'il est oublié, un code à 6 chiffres envoyé à l'adresse du compte.
/// Dans les deux cas, ce téléphone reste connecté, les autres appareils sont déconnectés et un email prévient.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _withCode = false; // false : mot de passe actuel ; true : code reçu par email
  bool _obscure = true;
  bool _saving = false;
  bool _sendingCode = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final t = AppStrings.of(context);
    setState(() {
      _sendingCode = true;
      _error = null;
    });
    try {
      await ref.read(authApiProvider).requestPasswordCode();
      if (mounted) setState(() => _withCode = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.changePasswordError(e));
    } finally {
      if (mounted) setState(() => _sendingCode = false);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    final t = AppStrings.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .changePassword(
            currentPassword: _withCode ? null : _current.text,
            code: _withCode ? _code.text.trim() : null,
            newPassword: _password.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.passwordChanged)));
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.changePasswordError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _visibility(AppStrings t) => IconButton(
    tooltip: _obscure ? t.showPassword : t.hidePassword,
    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
    onPressed: () => setState(() => _obscure = !_obscure),
  );

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final email = ref.watch(authControllerProvider).value?.email ?? '';

    return Scaffold(
      appBar: AppBar(title: Text(t.changePasswordTitle)),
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
                  Text(t.changePasswordIntro, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 20),
                  if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 16)],
                  if (!_withCode) ...[
                    AppTextField(
                      controller: _current,
                      label: t.currentPassword,
                      obscureText: _obscure,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.password],
                      validator: (v) => (v == null || v.isEmpty) ? t.passwordRequired : null,
                      suffix: _visibility(t),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _sendingCode ? null : _sendCode,
                        child: Text(t.forgotCurrentPassword),
                      ),
                    ),
                  ] else ...[
                    Text(t.codeSentTo(email), style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 12),
                    AppTextField(
                      controller: _code,
                      label: t.resetCode,
                      hint: '123456',
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                      validator: (v) => RegExp(r'^\d{6}$').hasMatch(v ?? '') ? null : t.resetCodeInvalid,
                    ),
                    Wrap(
                      spacing: 4,
                      children: [
                        TextButton(onPressed: _sendingCode ? null : _sendCode, child: Text(t.resendCodeShort)),
                        TextButton(
                          onPressed: () => setState(() {
                            _withCode = false;
                            _error = null;
                          }),
                          child: Text(t.useCurrentPassword),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  AppTextField(
                    controller: _password,
                    label: t.newPassword,
                    hint: t.passwordHint,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.newPassword],
                    validator: (v) {
                      if (v == null || v.isEmpty) return t.passwordRequired;
                      return v.length < 8 ? t.passwordTooShort : null;
                    },
                  ),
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
                  PrimaryButton(label: t.changePasswordTitle, loading: _saving, onPressed: _submit),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
