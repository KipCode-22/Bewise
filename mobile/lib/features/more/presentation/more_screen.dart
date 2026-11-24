import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/application/auth_controller.dart';
import '../../profile/application/profile_controller.dart';

/// Onglet « Plus » : tout ce qui n'a pas sa place dans la barre du bas.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final t = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.signOutConfirmTitle),
        content: Text(t.signOutConfirmBody),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(t.cancel)),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: Text(t.signOut)),
        ],
      ),
    );
    if (confirmed == true) await ref.read(authControllerProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final user = ref.watch(authControllerProvider).value;
    final profile = ref.watch(profileControllerProvider).value;
    final isAdmin = user?.isAdmin ?? false;
    final name = user == null ? '' : greetingName(chosenName: profile?.displayName, email: user.email);

    return Scaffold(
      appBar: AppBar(
        title: Text(t.tabMore, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                if (user != null) ...[
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: scheme.primary,
                        child: Text(
                          name.isEmpty ? '?' : name[0].toUpperCase(),
                          style: theme.textTheme.titleLarge?.copyWith(color: scheme.onPrimary),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: theme.textTheme.titleMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              user.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                ],
                _Group(
                  children: [
                    _MoreTile(
                      icon: Icons.person_outline_rounded,
                      label: t.profileSettings,
                      onTap: () => context.push(Routes.moreProfile),
                    ),
                    _MoreTile(
                      icon: Icons.account_balance_outlined,
                      label: t.wallets,
                      soon: true,
                      onTap: () => context.push(Routes.moreWallets),
                    ),
                    _MoreTile(
                      icon: Icons.category_outlined,
                      label: t.manageCategories,
                      onTap: () => context.push(Routes.moreCategories),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _Group(
                  children: [
                    _MoreTile(
                      icon: Icons.notifications_outlined,
                      label: t.alerts,
                      onTap: () => context.push(Routes.alerts),
                    ),
                    _MoreTile(
                      icon: Icons.event_repeat_outlined,
                      label: t.recurringCharges,
                      onTap: () => context.push(Routes.moreRecurring),
                    ),
                    _MoreTile(
                      icon: Icons.savings_outlined,
                      label: t.savingsGoals,
                      onTap: () => context.push(Routes.moreGoals),
                    ),
                    _MoreTile(
                      icon: Icons.handshake_outlined,
                      label: t.debtsTitle,
                      onTap: () => context.push(Routes.moreDebts),
                    ),
                    _MoreTile(
                      icon: Icons.payments_outlined,
                      label: t.myIncome,
                      onTap: () => context.push(Routes.moreIncome),
                    ),
                    _MoreTile(
                      icon: Icons.insights_outlined,
                      label: t.forecastsTitle,
                      onTap: () => context.push(Routes.moreForecasts),
                    ),
                    _MoreTile(
                      icon: Icons.query_stats_rounded,
                      label: t.analysisTitle,
                      onTap: () => context.push(Routes.moreAnalysis),
                    ),
                    _MoreTile(
                      icon: Icons.calculate_outlined,
                      label: t.simulator,
                      onTap: () => context.push(Routes.moreSimulator),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _Group(
                  children: [
                    _MoreTile(
                      icon: Icons.menu_book_outlined,
                      label: t.guideTitle,
                      onTap: () => context.push(Routes.moreGuide),
                    ),
                  ],
                ),
                // Visible uniquement pour un ADMIN. Ce n'est qu'un confort d'affichage : le serveur
                // refuse de toute façon toute route d'administration à un autre rôle.
                if (isAdmin) ...[
                  const SizedBox(height: 14),
                  _Group(
                    children: [
                      _MoreTile(
                        icon: Icons.admin_panel_settings_outlined,
                        label: t.administration,
                        onTap: () => context.push(Routes.moreAdmin),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                _Group(
                  children: [
                    _MoreTile(
                      icon: Icons.logout_rounded,
                      label: t.signOut,
                      color: scheme.error,
                      showChevron: false,
                      onTap: () => _confirmSignOut(context, ref),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 56, color: scheme.outline),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.soon = false,
    this.showChevron = true,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool soon;
  final bool showChevron;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tint = color ?? scheme.onSurface;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Row(
          children: [
            Icon(icon, color: color ?? scheme.primary),
            const SizedBox(width: 16),
            Expanded(
              child: Text(label, style: theme.textTheme.titleSmall?.copyWith(color: tint)),
            ),
            if (soon)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(10)),
                child: Text(
                  t.soonBadge,
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSecondaryContainer),
                ),
              ),
            if (showChevron) ...[
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ],
        ),
      ),
    );
  }
}
