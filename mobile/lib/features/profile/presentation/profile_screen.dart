import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/picker_field.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../auth/application/auth_controller.dart';
import '../../dashboard/application/dashboard_providers.dart';
import '../../security/application/two_factor_providers.dart';
import 'income_questions.dart';
import '../application/profile_controller.dart';

/// Profil et paramètres : nom, langue, date du prochain revenu. L'email et la devise sont en lecture seule.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final TextEditingController _name;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: ref.read(profileControllerProvider).value?.displayName ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Envoie les changements, affiche une confirmation ou l'erreur. Renvoie vrai en cas de succès.
  Future<bool> _save(Map<String, dynamic> changes, {bool confirm = false}) async {
    final t = AppStrings.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileControllerProvider.notifier).save(changes);
      if (!mounted) return true;
      if (confirm) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.profileSaved)));
      return true;
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = t.actionError(e));
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveName() => _save({'display_name': _name.text.trim()}, confirm: true);

  Future<void> _pickIncomeDate() async {
    final start = today();
    final current = ref.read(profileControllerProvider).value?.nextIncomeDate;
    final initial = current != null && !current.isBefore(start) ? current : start.add(const Duration(days: 7));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: start,
      lastDate: start.add(const Duration(days: 400)),
    );
    if (picked == null || !mounted) return;
    final saved = await _save({'next_income_date': toIsoDate(picked)}, confirm: true);
    // Le budget du jour dépend de cette date : on le recalcule.
    if (saved && mounted) {
      ref.invalidate(dashboardProvider);
      ref.invalidate(currentDashboardProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final user = ref.watch(authControllerProvider).value;
    final profile = ref.watch(profileControllerProvider).value;
    final twoFactor = ref.watch(twoFactorStatusProvider).value;

    return Scaffold(
      appBar: AppBar(
        title: Text(t.profileSettings, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                AppTextField(
                  controller: _name,
                  label: t.nameLabel,
                  hint: t.nameHint,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [LengthLimitingTextInputFormatter(60)],
                ),
                const SizedBox(height: 12),
                PrimaryButton(label: t.save, loading: _saving, onPressed: _saveName),
                if (_error != null) ...[const SizedBox(height: 16), ErrorBanner(_error!)],
                const SizedBox(height: 28),
                Text(t.languageSetting, style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'fr', label: Text('Français')),
                    ButtonSegment(value: 'en', label: Text('English')),
                  ],
                  selected: {profile?.language ?? 'fr'},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) => _save({'language': selection.first}),
                ),
                const SizedBox(height: 24),
                PickerField(
                  label: t.nextIncomeSetting,
                  value: profile?.nextIncomeDate == null ? null : formatDate(profile!.nextIncomeDate!, locale),
                  icon: Icons.calendar_today_outlined,
                  onTap: _pickIncomeDate,
                ),
                const SizedBox(height: 16),
                PickerField(
                  label: t.myIncome,
                  value: profile?.incomeFrequency == null ? null : t.incomeFrequencyLabel(profile!.incomeFrequency!),
                  icon: Icons.payments_outlined,
                  onTap: () => showIncomeQuestionsSheet(context),
                ),
                const SizedBox(height: 16),
                PickerField(
                  label: t.passwordSetting,
                  value: '••••••••',
                  icon: Icons.lock_outline_rounded,
                  onTap: () => context.push(Routes.morePassword),
                ),
                const SizedBox(height: 16),
                PickerField(
                  label: t.twoFactorTitle,
                  value: switch (twoFactor) {
                    null => null,
                    final s => s.enabled ? t.twoFactorOn : t.twoFactorOff,
                  },
                  icon: Icons.shield_outlined,
                  onTap: () => context.push(Routes.moreSecurity),
                ),
                const SizedBox(height: 28),
                _ReadOnlyRow(label: t.accountEmail, value: user?.email ?? '—'),
                Divider(height: 1, color: scheme.outline),
                _ReadOnlyRow(label: t.currencySetting, value: currencyLabel(profile?.currency ?? 'XAF')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReadOnlyRow extends StatelessWidget {
  const _ReadOnlyRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
          Flexible(
            child: Text(value, style: theme.textTheme.titleSmall, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}
