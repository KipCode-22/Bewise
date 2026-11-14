import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/auth_scaffold.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/primary_button.dart';
import '../data/auth_api.dart';

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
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
      await ref.read(authApiProvider).resetPassword(_code.text.trim(), _password.text);
      if (mounted) setState(() => _done = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.apiError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);

    if (_done) {
      return AuthScaffold(
        title: t.resetDoneTitle,
        subtitle: t.resetDoneBody,
        children: [PrimaryButton(label: t.signIn, onPressed: () => context.go(Routes.login))],
      );
    }

    return AuthScaffold(
      title: t.resetTitle,
      subtitle: t.resetSubtitle,
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 16)],
              AppTextField(
                controller: _code,
                label: t.resetCode,
                textInputAction: TextInputAction.next,
                validator: (v) => (v == null || v.trim().isEmpty) ? t.fieldRequired : null,
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _password,
                label: t.newPassword,
                hint: t.passwordHint,
                obscureText: _obscure,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                onSubmitted: (_) => _submit(),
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
              const SizedBox(height: 24),
              PrimaryButton(label: t.resetAction, loading: _loading, onPressed: _submit),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextButton(onPressed: () => context.go(Routes.login), child: Text(t.backToLogin)),
      ],
    );
  }
}
