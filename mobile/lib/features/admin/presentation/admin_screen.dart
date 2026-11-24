import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../categories/data/category.dart';
import '../application/admin_providers.dart';
import '../data/admin_api.dart';
import '../data/admin_models.dart';

BoxDecoration _card(ColorScheme scheme) => BoxDecoration(
  color: scheme.surface,
  borderRadius: BorderRadius.circular(20),
  border: Border.all(color: scheme.outline),
);

void _snack(BuildContext context, String text) {
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

/// Plus > Administration (cahier §7) : visible seulement pour un ADMIN, mais c'est le SERVEUR qui vérifie le rôle à
/// chaque appel. On y gère des comptes, des catégories communes et des paramètres ; jamais les finances privées.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.administration, style: theme.textTheme.titleLarge),
          backgroundColor: Colors.transparent,
          scrolledUnderElevation: 0,
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: t.adminTabOverview),
              Tab(text: t.adminTabUsers),
              Tab(text: t.adminTabCategories),
              Tab(text: t.adminTabSettings),
              Tab(text: t.adminTabAudit),
            ],
          ),
        ),
        body: const SafeArea(
          child: TabBarView(children: [_Overview(), _Users(), _Categories(), _Settings(), _Audit()]),
        ),
      ),
    );
  }
}

/// Liste défilante commune aux onglets, avec le rappel de confidentialité en tête.
class _Page extends StatelessWidget {
  const _Page({required this.children, this.onRefresh});

  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lock_outline_rounded, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t.adminPrivacyNote,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...children,
      ],
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list),
      ),
    );
  }
}

Widget _loadingOrError<T>(BuildContext context, AsyncValue<T> async, VoidCallback retry) {
  final t = AppStrings.of(context);
  final error = async.error;
  if (error is ApiException && error.code == 'ADMIN_2FA_REQUIRED') {
    // Le serveur exige la double authentification des administrateurs : on explique et on y mène.
    return Column(
      children: [
        Text(t.admin2faRequired, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () async {
            await context.push(Routes.moreSecurity);
            retry(); // au retour, on réessaie : l'accès est ouvert si la protection vient d'être activée
          },
          icon: const Icon(Icons.shield_outlined),
          label: Text(t.admin2faAction),
        ),
      ],
    );
  }
  if (async.hasError) {
    return Column(
      children: [
        Text(t.adminError),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: retry, child: Text(t.retry)),
      ],
    );
  }
  return const Padding(
    padding: EdgeInsets.all(32),
    child: Center(child: CircularProgressIndicator()),
  );
}

// ------------------------------------------------------------------------------------------------- Vue globale
class _Overview extends ConsumerWidget {
  const _Overview();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(adminStatsProvider);
    final stats = async.value;

    final children = <Widget>[];
    if (stats == null) {
      children.add(_loadingOrError(context, async, () => ref.invalidate(adminStatsProvider)));
    } else {
      // Activité : le nombre de personnes qui utilisent l'application en ce moment, en premier.
      children
        ..add(_OnlineCard(count: stats.onlineNow))
        ..add(const SizedBox(height: 12))
        ..add(
          _TileGrid(
            tiles: [
              ('active_24h', stats.active24h),
              ('active_7d', stats.active7d),
              ('active_users_30d', stats.activeUsers30d),
              ('active_sessions', stats.activeSessions),
            ],
          ),
        )
        ..add(const SizedBox(height: 20))
        ..add(Text(t.adminAccountsTitle, style: theme.textTheme.titleSmall))
        ..add(const SizedBox(height: 8))
        ..add(
          _TileGrid(
            tiles: [
              ('users_total', stats.usersTotal),
              ('users_active', stats.usersActive),
              ('users_suspended', stats.usersSuspended),
              ('admins', stats.admins),
              ('new_users_30d', stats.newUsers30d),
              ('onboarding_completed', stats.onboardingCompleted),
            ],
          ),
        )
        ..add(const SizedBox(height: 20))
        ..add(Text(t.adminUsageTitle, style: theme.textTheme.titleSmall))
        ..add(const SizedBox(height: 8))
        ..add(
          _TileGrid(
            tiles: [
              ('transactions_total', stats.transactionsTotal),
              ('transactions_30d', stats.transactions30d),
              ('goals_active', stats.goalsActive),
              ('debts_open', stats.debtsOpen),
              ('recurring_active', stats.recurringActive),
            ],
          ),
        )
        ..add(const SizedBox(height: 20))
        ..add(Text(t.adminSecurityTitle, style: theme.textTheme.titleSmall))
        ..add(const SizedBox(height: 8))
        ..add(
          _TileGrid(
            tiles: [
              ('login_failed', stats.security24h['login_failed'] ?? 0),
              ('login_blocked', stats.security24h['login_blocked'] ?? 0),
              ('password_resets', stats.security24h['password_resets'] ?? 0),
              ('password_changed', stats.security24h['password_changed'] ?? 0),
              ('two_factor_enabled', stats.twoFactorEnabled),
            ],
          ),
        );
      if (stats.situations.isNotEmpty) {
        children
          ..add(const SizedBox(height: 20))
          ..add(Text(t.adminSituationsTitle, style: theme.textTheme.titleSmall))
          ..add(const SizedBox(height: 8));
        final total = stats.situations.fold<int>(0, (sum, e) => sum + e.$2);
        for (final (code, count) in stats.situations) {
          children.add(
            _BarRow(
              label: code == 'NONE' ? t.situationNotSet : t.situationLabel(code),
              value: count,
              fraction: total == 0 ? 0 : count / total,
            ),
          );
        }
      }
      children
        ..add(const SizedBox(height: 16))
        ..add(Text(t.signupsTitle, style: theme.textTheme.titleSmall))
        ..add(const SizedBox(height: 8));
      final maxCount = stats.signupsByMonth.fold<int>(0, (m, e) => e.$2 > m ? e.$2 : m);
      for (final (month, count) in stats.signupsByMonth) {
        final parts = month.split('-');
        final label = MaterialLocalizations.of(context)
            .formatMonthYear(DateTime(int.parse(parts[0]), int.parse(parts[1])));
        children.add(_BarRow(label: label, value: count, fraction: maxCount == 0 ? 0 : count / maxCount));
      }
      children
        ..add(const SizedBox(height: 16))
        ..add(Text(t.adminOnlineHelp, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)));
    }
    return _Page(
      onRefresh: () async {
        ref.invalidate(adminStatsProvider);
        try {
          await ref.read(adminStatsProvider.future);
        } catch (_) {}
      },
      children: children,
    );
  }
}

/// « Connectés maintenant » : mis en avant, avec un point vert.
class _OnlineCard extends StatelessWidget {
  const _OnlineCard({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: count > 0 ? Colors.green : scheme.outline, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.onlineNowTitle, style: theme.textTheme.titleSmall?.copyWith(color: scheme.onPrimaryContainer)),
                Text(t.onlineNowHelp, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onPrimaryContainer)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text('$count', style: theme.textTheme.headlineMedium?.copyWith(color: scheme.onPrimaryContainer)),
        ],
      ),
    );
  }
}

/// Grille de nombres, deux par ligne.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.tiles});

  final List<(String, int)> tiles;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final (code, value) in tiles)
              Container(
                width: width,
                padding: const EdgeInsets.all(14),
                decoration: _card(scheme),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$value', style: theme.textTheme.headlineSmall),
                    Text(t.statLabel(code), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Une ligne de barre horizontale : libellé, barre proportionnelle, nombre.
class _BarRow extends StatelessWidget {
  const _BarRow({required this.label, required this.value, required this.fraction});

  final String label;
  final int value;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: theme.textTheme.bodySmall, overflow: TextOverflow.ellipsis),
          ),
          Expanded(
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: fraction <= 0 ? 0.0 : fraction.clamp(0.02, 1.0),
              child: Container(
                height: 8,
                decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(4)),
              ),
            ),
          ),
          SizedBox(
            width: 36,
            child: Text('$value', textAlign: TextAlign.end, style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------------------------------------- Utilisateurs
class _Users extends ConsumerStatefulWidget {
  const _Users();

  @override
  ConsumerState<_Users> createState() => _UsersState();
}

class _UsersState extends ConsumerState<_Users> with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  Future<void> _toggle(AdminUser user) async {
    final t = AppStrings.of(context);
    if (user.isActive) {
      final ok = await confirmDialog(
        context,
        title: t.suspendConfirmTitle,
        body: t.suspendConfirmBody,
        action: t.suspendUser,
        danger: true,
      );
      if (!ok || !mounted) return;
    }
    try {
      await ref.read(adminApiProvider).setStatus(user.id, active: !user.isActive);
      ref.invalidate(adminUsersProvider);
      ref.invalidate(adminStatsProvider);
      ref.invalidate(adminAuditProvider);
      if (mounted) _snack(context, t.userStatusChanged);
    } on ApiException catch (e) {
      if (mounted) _snack(context, t.adminActionError(e));
    }
  }

  Future<void> _support(AdminUser user) async {
    final reason = await showDialog<String>(context: context, builder: (_) => const _ReasonDialog());
    if (reason == null || !mounted) return;
    final t = AppStrings.of(context);
    try {
      final info = await ref.read(adminApiProvider).supportAccess(user.id, reason: reason);
      ref.invalidate(adminAuditProvider);
      if (!mounted) return;
      final locale = Localizations.localeOf(context);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(info.user.email),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (info.situation != null) Text(t.situationLabel(info.situation!)),
              Text(t.supportOnboarding(info.onboardingCompleted)),
              const SizedBox(height: 6),
              Text(t.supportCounts(info.transactions, info.goals, info.debts, info.recurringCharges)),
              if (info.firstActivity != null && info.lastActivity != null) ...[
                const SizedBox(height: 6),
                Text(
                  t.supportActivity(formatDate(info.firstActivity!, locale), formatDate(info.lastActivity!, locale)),
                ),
              ],
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(t.back))],
        ),
      );
    } on ApiException catch (e) {
      if (mounted) _snack(context, t.adminActionError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final async = ref.watch(adminUsersProvider(_query));
    final users = async.value;

    final children = <Widget>[
      TextField(
        controller: _search,
        onChanged: _onSearch,
        decoration: InputDecoration(
          hintText: t.usersSearchHint,
          prefixIcon: const Icon(Icons.search_rounded),
          filled: true,
          fillColor: scheme.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      const SizedBox(height: 12),
    ];
    if (users == null) {
      children.add(_loadingOrError(context, async, () => ref.invalidate(adminUsersProvider(_query))));
    } else if (users.isEmpty) {
      children.add(Text(t.noUsersFound, style: theme.textTheme.bodyMedium));
    } else {
      for (final user in users) {
        children.add(
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 8),
            decoration: _card(scheme),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(user.email, style: theme.textTheme.titleSmall, overflow: TextOverflow.ellipsis),
                    ),
                    if (user.isAdmin)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Text(t.adminBadge, style: theme.textTheme.labelSmall?.copyWith(color: scheme.primary)),
                      ),
                    if (!user.isActive)
                      Padding(
                        padding: const EdgeInsets.only(left: 6, right: 8),
                        child: Text(
                          t.userSuspendedBadge,
                          style: theme.textTheme.labelSmall?.copyWith(color: scheme.error),
                        ),
                      ),
                  ],
                ),
                if (user.isOnline(DateTime.now()))
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(t.onlineBadge, style: theme.textTheme.bodySmall?.copyWith(color: Colors.green.shade700)),
                    ],
                  )
                else if (user.lastSeenAt != null)
                  Text(
                    t.lastSeen(formatDate(user.lastSeenAt!, locale)),
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                Text(
                  user.lastLoginAt == null ? t.neverLoggedIn : t.lastLogin(formatDate(user.lastLoginAt!, locale)),
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: () => _toggle(user),
                      child: Text(user.isActive ? t.suspendUser : t.reactivateUser),
                    ),
                    TextButton(onPressed: () => _support(user), child: Text(t.supportAccess)),
                  ],
                ),
              ],
            ),
          ),
        );
      }
    }
    return _Page(
      onRefresh: () async {
        ref.invalidate(adminUsersProvider(_query));
        try {
          await ref.read(adminUsersProvider(_query).future);
        } catch (_) {}
      },
      children: children,
    );
  }
}

/// Motif obligatoire d'un accès exceptionnel (cahier §7.3). Renvoie le motif, ou null si l'on annule.
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog();

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final t = AppStrings.of(context);
    final value = _reason.text.trim();
    if (value.length < 10) {
      setState(() => _error = t.supportReasonTooShort);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    return AlertDialog(
      title: Text(t.supportReasonTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.supportReasonBody),
          const SizedBox(height: 12),
          AppTextField(
            controller: _reason,
            label: t.supportReasonLabel,
            errorText: _error,
            inputFormatters: [LengthLimitingTextInputFormatter(255)],
            autofocus: true,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t.cancel)),
        FilledButton(onPressed: _submit, child: Text(t.supportAccessAction)),
      ],
    );
  }
}

// ------------------------------------------------------------------------------------------------- Catégories communes
class _Categories extends ConsumerWidget {
  const _Categories();

  Future<void> _edit(BuildContext context, WidgetRef ref, {Category? existing}) async {
    final t = AppStrings.of(context);
    final result = await showDialog<(String, FlowType)>(
      context: context,
      builder: (_) => _CategoryDialog(existing: existing),
    );
    if (result == null || !context.mounted) return;
    try {
      final api = ref.read(adminApiProvider);
      if (existing == null) {
        await api.createCommonCategory(name: result.$1, type: result.$2 == FlowType.expense ? 'EXPENSE' : 'INCOME');
      } else if (result.$1 != existing.name) {
        await api.updateCommonCategory(existing.id, {'name': result.$1});
      }
      ref.invalidate(adminCategoriesProvider);
    } on ApiException catch (e) {
      if (context.mounted) _snack(context, t.adminActionError(e));
    }
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref, Category category) async {
    final t = AppStrings.of(context);
    try {
      await ref.read(adminApiProvider).updateCommonCategory(category.id, {'is_active': !category.isActive});
      ref.invalidate(adminCategoriesProvider);
    } on ApiException catch (e) {
      if (context.mounted) _snack(context, t.adminActionError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(adminCategoriesProvider);
    final categories = async.value;

    final children = <Widget>[
      Text(t.adminCategoriesNote, style: theme.textTheme.bodyMedium),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _edit(context, ref),
          icon: const Icon(Icons.add_rounded),
          label: Text(t.addCategory),
        ),
      ),
    ];
    if (categories == null) {
      children.add(_loadingOrError(context, async, () => ref.invalidate(adminCategoriesProvider)));
    } else {
      for (final type in [FlowType.expense, FlowType.income]) {
        children
          ..add(const SizedBox(height: 8))
          ..add(Text(type == FlowType.expense ? t.filterExpenses : t.filterIncomes, style: theme.textTheme.titleSmall));
        for (final category in categories.where((c) => c.type == type)) {
          children.add(
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.categoryName(category.code, category.name)),
              subtitle: category.isActive
                  ? null
                  : Text(t.inactiveBadge, style: theme.textTheme.bodySmall?.copyWith(color: scheme.error)),
              trailing: PopupMenuButton<String>(
                onSelected: (choice) =>
                    choice == 'rename' ? _edit(context, ref, existing: category) : _toggle(context, ref, category),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'rename', child: Text(t.rename)),
                  PopupMenuItem(value: 'toggle', child: Text(category.isActive ? t.deactivate : t.reactivate)),
                ],
              ),
            ),
          );
        }
      }
    }
    return _Page(
      onRefresh: () async {
        ref.invalidate(adminCategoriesProvider);
        try {
          await ref.read(adminCategoriesProvider.future);
        } catch (_) {}
      },
      children: children,
    );
  }
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({this.existing});

  final Category? existing;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late FlowType _type = widget.existing?.type ?? FlowType.expense;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    return AlertDialog(
      title: Text(widget.existing == null ? t.newCategoryTitle : t.renameCategoryTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.existing == null) ...[
            SegmentedButton<FlowType>(
              segments: [
                ButtonSegment(value: FlowType.expense, label: Text(t.filterExpenses)),
                ButtonSegment(value: FlowType.income, label: Text(t.filterIncomes)),
              ],
              selected: {_type},
              showSelectedIcon: false,
              onSelectionChanged: (selection) => setState(() => _type = selection.first),
            ),
            const SizedBox(height: 12),
          ],
          AppTextField(
            controller: _name,
            label: t.categoryNameLabel,
            errorText: _error,
            autofocus: true,
            inputFormatters: [LengthLimitingTextInputFormatter(50)],
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t.cancel)),
        FilledButton(
          onPressed: () {
            final name = _name.text.trim();
            if (name.isEmpty) {
              setState(() => _error = t.categoryNameRequired);
              return;
            }
            Navigator.of(context).pop((name, _type));
          },
          child: Text(t.save),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------------------------------------- Paramètres
class _Settings extends ConsumerStatefulWidget {
  const _Settings();

  @override
  ConsumerState<_Settings> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<_Settings> {
  Future<void> _save(String key, Object? value) async {
    final t = AppStrings.of(context);
    try {
      await ref.read(adminApiProvider).updateSettings({key: value});
      ref.invalidate(adminSettingsProvider);
      ref.invalidate(adminAuditProvider);
      if (mounted) _snack(context, t.settingsSaved);
    } on ApiException catch (e) {
      if (mounted) _snack(context, t.adminActionError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final async = ref.watch(adminSettingsProvider);
    final items = async.value;

    final children = <Widget>[];
    if (items == null) {
      children.add(_loadingOrError(context, async, () => ref.invalidate(adminSettingsProvider)));
    } else {
      for (final item in items) {
        Widget control;
        switch (item.kind) {
          case 'bool':
            control = Switch(value: item.value == true, onChanged: (value) => _save(item.key, value));
          case 'language':
            control = SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'fr', label: Text('FR')),
                ButtonSegment(value: 'en', label: Text('EN')),
              ],
              selected: {item.value as String},
              showSelectedIcon: false,
              onSelectionChanged: (selection) => _save(item.key, selection.first),
            );
          case 'currency':
            control = DropdownButton<String>(
              value: item.value as String,
              items: [
                for (final code in {'XAF', 'XOF', 'EUR', 'USD', item.value as String})
                  DropdownMenuItem(value: code, child: Text(currencyLabel(code))),
              ],
              onChanged: (value) => _save(item.key, value),
            );
          default:
            final value = item.value as int;
            control = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove_rounded),
                  onPressed: item.minimum != null && value <= item.minimum! ? null : () => _save(item.key, value - 1),
                ),
                Text('$value', style: theme.textTheme.titleMedium),
                IconButton(
                  icon: const Icon(Icons.add_rounded),
                  onPressed: item.maximum != null && value >= item.maximum! ? null : () => _save(item.key, value + 1),
                ),
              ],
            );
        }
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.settingLabel(item.key), style: theme.textTheme.bodyLarge),
                if (item.minimum != null && item.maximum != null)
                  Text(t.settingRange(item.minimum!, item.maximum!), style: theme.textTheme.bodySmall),
                Align(alignment: Alignment.centerLeft, child: control),
              ],
            ),
          ),
        );
      }
    }
    return _Page(children: children);
  }
}

// ------------------------------------------------------------------------------------------------- Journal
class _Audit extends ConsumerStatefulWidget {
  const _Audit();

  @override
  ConsumerState<_Audit> createState() => _AuditState();
}

class _AuditState extends ConsumerState<_Audit> {
  static const _actions = [
    'ADMIN_SUPPORT_ACCESS',
    'ADMIN_USER_STATUS_CHANGED',
    'ADMIN_SETTINGS_UPDATED',
    'ADMIN_CATEGORY_CREATED',
    'ADMIN_CATEGORY_UPDATED',
    'LOGIN_SUCCESS',
    'LOGIN_FAILED',
    'LOGIN_RATE_LIMITED',
    'REFRESH_REUSE_DETECTED',
    'TWO_FACTOR_ENABLED',
    'TWO_FACTOR_DISABLED',
  ];
  String? _action;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final async = ref.watch(adminAuditProvider(_action));
    final entries = async.value;

    final children = <Widget>[
      DropdownButton<String?>(
        value: _action,
        isExpanded: true,
        items: [
          DropdownMenuItem<String?>(value: null, child: Text(t.auditFilterAll)),
          for (final action in _actions)
            DropdownMenuItem<String?>(value: action, child: Text(t.auditActionLabel(action))),
        ],
        onChanged: (value) => setState(() => _action = value),
      ),
      const SizedBox(height: 8),
    ];
    if (entries == null) {
      children.add(_loadingOrError(context, async, () => ref.invalidate(adminAuditProvider(_action))));
    } else if (entries.isEmpty) {
      children.add(Text(t.auditEmpty));
    } else {
      for (final entry in entries) {
        final reason = entry.details?['reason'] as String?;
        final who = [
          if (entry.actorEmail != null) t.auditBy(entry.actorEmail!),
          if (entry.targetEmail != null && entry.targetEmail != entry.actorEmail) t.auditOn(entry.targetEmail!),
        ].join(' · ');
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.auditActionLabel(entry.action), style: theme.textTheme.bodyLarge),
                Text(
                  [formatDate(entry.createdAt, locale), if (who.isNotEmpty) who].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                if (reason != null) Text(t.auditReason(reason), style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        );
      }
    }
    return _Page(
      onRefresh: () async {
        ref.invalidate(adminAuditProvider(_action));
        try {
          await ref.read(adminAuditProvider(_action).future);
        } catch (_) {}
      },
      children: children,
    );
  }
}
