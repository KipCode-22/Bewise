import 'package:flutter/material.dart';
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
import '../data/auth_api.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _loading = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _goToCode() {
    final email = _email.text.trim();
    context.go(Uri(path: Routes.resetPassword, queryParameters: {if (email.isNotEmpty) 'email': email}).toString());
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
      await ref.read(authApiProvider).forgotPassword(_email.text.trim());
      if (mounted) setState(() => _sent = true);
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

    if (_sent) {
      return AuthScaffold(
        title: t.forgotSentTitle,
        subtitle: t.forgotSentBody,
        children: [
          PrimaryButton(label: t.enterCode, onPressed: _goToCode),
          const SizedBox(height: 8),
          TextButton(onPressed: () => context.go(Routes.login), child: Text(t.backToLogin)),
        ],
      );
    }

    return AuthScaffold(
      title: t.forgotTitle,
      subtitle: t.forgotSubtitle,
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 16)],
              AppTextField(
                controller: _email,
                label: t.email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.email],
                onSubmitted: (_) => _submit(),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return t.emailRequired;
                  return isValidEmail(v) ? null : t.emailInvalid;
                },
              ),
              const SizedBox(height: 24),
              PrimaryButton(label: t.sendLink, loading: _loading, onPressed: _submit),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextButton(onPressed: _goToCode, child: Text(t.haveCode)),
        TextButton(
          onPressed: () => context.go(Routes.login),
          style: TextButton.styleFrom(foregroundColor: scheme.onSurfaceVariant),
          child: Text(t.backToLogin),
        ),
      ],
    );
  }
}
