import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/primary_button.dart';
import '../application/two_factor_providers.dart';
import '../data/two_factor_api.dart';
import 'otp_field.dart';

/// Profil > Double authentification : configurer (clé + premier code), ou désactiver (avec un code).
class TwoFactorScreen extends ConsumerStatefulWidget {
  const TwoFactorScreen({super.key});

  @override
  ConsumerState<TwoFactorScreen> createState() => _TwoFactorScreenState();
}

class _TwoFactorScreenState extends ConsumerState<TwoFactorScreen> {
  final _code = TextEditingController();
  TwoFactorSetup? _setup; // clé en attente de confirmation
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String _message(AppStrings t, ApiException e) {
    if (e.code == 'OTP_INVALID') return t.errOtpInvalid;
    return t.actionError(e);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = _message(AppStrings.of(context), e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() => _run(() async {
    final setup = await ref.read(twoFactorApiProvider).setup();
    if (mounted) setState(() => _setup = setup);
  });

  Future<void> _confirm({required bool enable}) async {
    final t = AppStrings.of(context);
    if (!OtpField.isComplete(_code.text)) {
      setState(() => _error = t.otpRequired);
      return;
    }
    await _run(() async {
      final api = ref.read(twoFactorApiProvider);
      enable ? await api.enable(_code.text.trim()) : await api.disable(_code.text.trim());
      ref.invalidate(twoFactorStatusProvider);
      if (!mounted) return;
      setState(() {
        _setup = null;
        _code.clear();
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(enable ? t.twoFactorEnabledMsg : t.twoFactorDisabledMsg)));
    });
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppStrings.of(context).copied)));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(twoFactorStatusProvider);
    final status = async.value;

    final List<Widget> children;
    if (async.hasError && status == null) {
      children = [
        Text(t.twoFactorLoadError),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () => ref.invalidate(twoFactorStatusProvider), child: Text(t.retry)),
      ];
    } else if (status == null) {
      children = const [
        Center(
          child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()),
        ),
      ];
    } else {
      children = [
        Row(
          children: [
            Icon(
              status.enabled ? Icons.verified_user_outlined : Icons.shield_outlined,
              color: status.enabled ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(t.twoFactorTitle, style: theme.textTheme.titleMedium)),
            Text(status.enabled ? t.twoFactorOn : t.twoFactorOff, style: theme.textTheme.titleSmall),
          ],
        ),
        const SizedBox(height: 12),
        Text(t.twoFactorIntro, style: theme.textTheme.bodyMedium),
        if (status.required && !status.enabled) ...[
          const SizedBox(height: 12),
          Text(t.twoFactorRequiredNote, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error)),
        ],
        const SizedBox(height: 24),
        if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 16)],
        if (status.enabled) ...[
          Text(t.twoFactorDisableHelp, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          OtpField(controller: _code, autofocus: false, onSubmitted: (_) => _confirm(enable: false)),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: _busy ? null : () => _confirm(enable: false), child: Text(t.twoFactorDisable)),
        ] else if (_setup == null)
          PrimaryButton(label: t.twoFactorStart, loading: _busy, onPressed: _start)
        else ...[
          Text(t.twoFactorStep1, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          Text(t.twoFactorStep2, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
            child: SelectableText(
              _setup!.groupedSecret,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(fontFamily: 'monospace', letterSpacing: 1.5),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _copy(_setup!.secret),
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: Text(t.copyKey),
            ),
          ),
          const SizedBox(height: 8),
          Text(t.twoFactorStep3, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          OtpField(controller: _code, onSubmitted: (_) => _confirm(enable: true)),
          const SizedBox(height: 16),
          PrimaryButton(label: t.twoFactorEnable, loading: _busy, onPressed: () => _confirm(enable: true)),
        ],
      ];
    }

    return Scaffold(
      appBar: AppBar(title: Text(t.twoFactorTitle)),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}
