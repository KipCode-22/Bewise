import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/navigation/hero_tags.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/brand.dart';
import '../../../shared/widgets/diamond_pattern.dart';
import '../../alerts/application/alerts_providers.dart';
import '../../auth/application/auth_controller.dart';
import '../../forecasts/presentation/forecast_home_card.dart';
import '../../dashboard/application/dashboard_providers.dart';
import '../../dashboard/presentation/dashboard_section.dart';
import '../../profile/application/profile_controller.dart';
import '../../profile/data/profile.dart';
import '../../transactions/application/transaction_providers.dart';
import '../../transactions/data/transaction.dart';
import '../../transactions/presentation/add_transaction_sheet.dart';
import '../../transactions/presentation/transaction_tile.dart';

/// Accueil : solde calculé par le serveur et dernières opérations.
/// Le tableau de bord complet (budget disponible, graphiques) arrive à l'étape 4.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final user = ref.watch(authControllerProvider).value;
    final profile = ref.watch(profileControllerProvider).value;
    final balance = ref.watch(balanceProvider).value;
    final alertCount = ref.watch(alertCountProvider);

    Future<void> refresh() async {
      ref.invalidate(balanceProvider);
      ref.invalidate(dashboardProvider);
      ref.invalidate(recentTransactionsProvider);
      try {
        await ref.read(recentTransactionsProvider.future);
      } catch (_) {}
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: HeroTags.home,
        tooltip: t.add,
        onPressed: () => showAddTransactionSheet(context),
        child: const Icon(Icons.add_rounded),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
                children: [
                  Row(
                    children: [
                      const BrandMark(size: 40),
                      const SizedBox(width: 10),
                      Wordmark(size: 26, color: scheme.onSurface, accent: scheme.primary),
                      const Spacer(),
                      IconButton(
                        tooltip: t.alerts,
                        onPressed: () => context.push(Routes.alerts),
                        icon: Badge(
                          label: Text('$alertCount'),
                          isLabelVisible: alertCount > 0,
                          child: const Icon(Icons.notifications_outlined),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  if (user != null) Text(
                      t.hello(greetingName(chosenName: profile?.displayName, email: user.email)),
                      style: theme.textTheme.headlineSmall,
                    ),
                  const SizedBox(height: 18),
                  if (profile != null) _BalanceCard(profile: profile, balance: balance),
                  const SizedBox(height: 20),
                  const DashboardSection(),
                  const ForecastHomeCard(),
                  const SizedBox(height: 28),
                  const _RecentSection(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.profile, required this.balance});

  final Profile profile;

  /// Solde calculé par le serveur ; null tant qu'il n'est pas chargé (on montre alors le solde de départ).
  final Balance? balance;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context);
    final nextIncome = profile.nextIncomeDate;
    final asOf = balance?.openingBalanceDate ?? profile.openingBalanceDate;
    final onCard = AppColors.mist;
    final soft = Color.lerp(AppColors.forest, onCard, 0.75);
    final currency = balance?.currency ?? profile.currency;
    final tabular = const [FontFeature.tabularFigures()];

    Widget stat(String label, String value) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: soft)),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(color: onCard, fontFeatures: tabular),
              ),
            ],
          ),
        );

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        color: AppColors.forest,
        child: Stack(
          children: [
            const Positioned.fill(child: HeroPattern(base: AppColors.forest)),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    balance == null ? t.startBalance : t.currentBalance,
                    style: theme.textTheme.titleMedium?.copyWith(color: soft),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    formatMoney(balance?.balance ?? profile.openingBalance, currency, locale),
                    style: theme.textTheme.headlineMedium?.copyWith(color: onCard, fontFeatures: tabular),
                  ),
                  if (asOf != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      t.asOf(formatDate(asOf, locale)),
                      style: theme.textTheme.bodyMedium?.copyWith(color: Color.lerp(AppColors.forest, onCard, 0.7)),
                    ),
                  ],
                  if (balance != null) ...[
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        stat(t.receivedLabel, '+ ${formatMoney(balance!.incomeConfirmed, currency, locale)}'),
                        stat(t.spentLabel, '\u2212 ${formatMoney(balance!.expense, currency, locale)}'),
                      ],
                    ),
                    if (balance!.hasExpectedIncome) ...[
                      const SizedBox(height: 10),
                      Text(
                        t.expectedNote(formatMoney(balance!.incomeExpected, currency, locale)),
                        style: theme.textTheme.bodyMedium?.copyWith(color: soft),
                      ),
                    ],
                  ],
                  if (nextIncome != null) ...[
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: AppColors.sun, borderRadius: BorderRadius.circular(20)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.event_outlined, size: 18, color: AppColors.ink),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              t.nextIncomeIn(daysUntil(nextIncome)),
                              style: theme.textTheme.labelLarge?.copyWith(color: AppColors.ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentSection extends ConsumerWidget {
  const _RecentSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final recent = ref.watch(recentTransactionsProvider);
    final currency = ref.watch(currencyProvider);
    final items = recent.value;

    Widget content;
    if (items == null) {
      content = recent.hasError
          ? Column(
              children: [
                Text(t.loadError, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => ref.invalidate(recentTransactionsProvider), child: Text(t.retry)),
              ],
            )
          : const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    } else if (items.isEmpty) {
      content = Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outline),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.receipt_long_outlined, color: scheme.onSecondaryContainer),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.emptyRecentTitle, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    t.emptyRecentBody,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      content = Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outline),
        ),
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 1, indent: 72, color: scheme.outline),
              TransactionTile(
                transaction: items[i],
                currency: currency,
                onTap: () => context.push(Routes.transactionEdit, extra: items[i]),
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(t.recentTitle, style: theme.textTheme.titleMedium)),
            TextButton(onPressed: () => context.go(Routes.transactions), child: Text(t.seeAll)),
          ],
        ),
        const SizedBox(height: 8),
        content,
      ],
    );
  }
}
