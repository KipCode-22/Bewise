import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/navigation/hero_tags.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/flow_type.dart';
import '../../categories/application/categories_providers.dart';
import '../../categories/presentation/category_picker_sheet.dart';
import '../application/transaction_providers.dart';
import '../data/transaction.dart';
import 'add_transaction_sheet.dart';
import 'delete_transaction.dart';
import 'transaction_tile.dart';

class _DayGroup {
  _DayGroup(this.day, this.items);

  final DateTime day;
  final List<Transaction> items;
}

/// Les opérations sont déjà triées de la plus récente à la plus ancienne : on regroupe par jour.
List<_DayGroup> _groupByDay(List<Transaction> items) {
  final groups = <_DayGroup>[];
  for (final transaction in items) {
    final d = transaction.occurredOn;
    final day = DateTime(d.year, d.month, d.day);
    if (groups.isNotEmpty && groups.last.day == day) {
      groups.last.items.add(transaction);
    } else {
      groups.add(_DayGroup(day, [transaction]));
    }
  }
  return groups;
}

/// Historique : recherche, filtres (type, période, catégorie), pagination infinie, balayage pour supprimer.
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(transactionFilterProvider).query;
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 320) {
      ref.read(transactionListProvider.notifier).loadMore();
    }
  }

  /// On attend une courte pause dans la frappe avant d'interroger le serveur (une requête par lettre serait inutile).
  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      final filter = ref.read(transactionFilterProvider);
      if (filter.query != text.trim()) {
        ref.read(transactionFilterProvider.notifier).set(filter.withQuery(text.trim()));
      }
    });
  }

  Future<void> _pickRange() async {
    final now = today();
    final current = ref.read(transactionFilterProvider);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5, 1, 1),
      lastDate: DateTime(now.year + 2, 12, 31),
      initialDateRange: current.dateFrom != null && current.dateTo != null
          ? DateTimeRange(start: current.dateFrom!, end: current.dateTo!)
          : null,
    );
    if (picked == null || !mounted) return;
    final filter = ref.read(transactionFilterProvider);
    ref.read(transactionFilterProvider.notifier).set(
          filter.withPreset(PeriodPreset.custom, from: picked.start, to: picked.end),
        );
  }

  Future<void> _pickCategory() async {
    final filter = ref.read(transactionFilterProvider);
    try {
      final categories = await ref.read(categoriesProvider(filter.type).future);
      if (!mounted) return;
      final t = AppStrings.of(context);
      final choice = await showCategoryPicker(
        context,
        categories: categories,
        selectedId: filter.categoryId,
        noneLabel: t.allCategories,
      );
      if (choice == null || !mounted) return;
      final category = choice.category;
      final latest = ref.read(transactionFilterProvider);
      ref.read(transactionFilterProvider.notifier).set(
            latest.withCategory(
              category?.id,
              category == null ? null : t.categoryName(category.code, category.name),
            ),
          );
    } on ApiException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppStrings.of(context).categoriesError)));
    }
  }

  void _clearFilters() {
    _search.clear();
    ref.read(transactionFilterProvider.notifier).set(const TransactionFilter());
  }

  Widget _filters(AppStrings t, TransactionFilter filter) {
    final notifier = ref.read(transactionFilterProvider.notifier);
    final locale = Localizations.localeOf(context);

    Widget chip(String label, bool selected, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text(label),
            selected: selected,
            showCheckmark: false,
            onSelected: (_) => onTap(),
          ),
        );

    final customLabel = filter.preset == PeriodPreset.custom && filter.dateFrom != null && filter.dateTo != null
        ? '${formatDate(filter.dateFrom!, locale)} \u2013 ${formatDate(filter.dateTo!, locale)}'
        : t.periodCustom;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          chip(t.filterAll, filter.type == null, () => notifier.set(filter.withType(null))),
          chip(t.filterExpenses, filter.type == FlowType.expense, () => notifier.set(filter.withType(FlowType.expense))),
          chip(t.filterIncomes, filter.type == FlowType.income, () => notifier.set(filter.withType(FlowType.income))),
          const SizedBox(width: 12),
          chip(t.periodAll, filter.preset == PeriodPreset.all, () => notifier.set(filter.withPreset(PeriodPreset.all))),
          chip(t.periodMonth, filter.preset == PeriodPreset.month, () => notifier.set(filter.withPreset(PeriodPreset.month))),
          chip(t.periodWeek, filter.preset == PeriodPreset.week, () => notifier.set(filter.withPreset(PeriodPreset.week))),
          chip(customLabel, filter.preset == PeriodPreset.custom, _pickRange),
          const SizedBox(width: 12),
          chip(filter.categoryName ?? t.categoryFilter, filter.categoryId != null, _pickCategory),
        ],
      ),
    );
  }

  String _dayLabel(AppStrings t, DateTime day, Locale locale) {
    final now = today();
    if (day == now) return t.today;
    if (day == DateTime(now.year, now.month, now.day - 1)) return t.yesterday;
    return formatDate(day, locale);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final filter = ref.watch(transactionFilterProvider);
    final listState = ref.watch(transactionListProvider);
    final currency = ref.watch(currencyProvider);
    final data = listState.value;

    Widget body;
    if (data == null) {
      body = listState.hasError
          ? _MessageState(
              icon: Icons.cloud_off_outlined,
              title: t.loadError,
              actionLabel: t.retry,
              onAction: () => ref.invalidate(transactionListProvider),
            )
          : const Center(child: CircularProgressIndicator());
    } else if (data.items.isEmpty) {
      body = _MessageState(
        icon: filter.isActive ? Icons.search_off_rounded : Icons.receipt_long_outlined,
        title: filter.isActive ? t.noResultsTitle : t.emptyRecentTitle,
        message: filter.isActive ? t.noResultsBody : t.emptyRecentBody,
        actionLabel: filter.isActive ? t.clearFilters : null,
        onAction: filter.isActive ? _clearFilters : null,
      );
    } else {
      final groups = _groupByDay(data.items);
      body = RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(transactionListProvider);
          try {
            await ref.read(transactionListProvider.future);
          } catch (_) {}
        },
        child: ListView.builder(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
          itemCount: groups.length + 2,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  t.operationsCount(data.total),
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              );
            }
            if (index == groups.length + 1) {
              return data.isLoadingMore
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : const SizedBox.shrink();
            }
            final group = groups[index - 1];
            return Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text(
                      _dayLabel(t, group.day, locale),
                      style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: scheme.outline),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < group.items.length; i++) ...[
                          if (i > 0) Divider(height: 1, indent: 72, color: scheme.outline),
                          Dismissible(
                            key: ValueKey(group.items[i].id),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              color: scheme.error,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 24),
                              child: Icon(Icons.delete_outline_rounded, color: scheme.onError),
                            ),
                            // On ne retire jamais la ligne ici : après la suppression, la liste est rechargée.
                            confirmDismiss: (_) async {
                              await confirmAndDeleteTransaction(context, ref, group.items[i].id);
                              return false;
                            },
                            child: TransactionTile(
                              transaction: group.items[i],
                              currency: currency,
                              onTap: () => context.push(Routes.transactionEdit, extra: group.items[i]),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.operationsTitle, style: theme.textTheme.titleLarge),
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: HeroTags.transactions,
        tooltip: t.add,
        onPressed: () => showAddTransactionSheet(context),
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: TextField(
              controller: _search,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: t.searchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: scheme.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: scheme.outline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: scheme.outline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: scheme.primary, width: 2),
                ),
              ),
            ),
          ),
          _filters(t, filter),
          if (filter.isActive)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 12),
                child: TextButton(onPressed: _clearFilters, child: Text(t.clearFilters)),
              ),
            ),
          if (listState.isLoading && data != null) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({required this.icon, required this.title, this.message, this.actionLabel, this.onAction});

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: scheme.onSurfaceVariant),
            const SizedBox(height: 14),
            Text(title, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
