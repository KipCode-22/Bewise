import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../shared/models/flow_type.dart';
import '../../../shared/widgets/category_icon.dart';
import '../data/debt.dart';

/// Petits éléments partagés par les écrans des dettes.

BoxDecoration debtCardDecoration(ColorScheme scheme) => BoxDecoration(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: scheme.outline),
    );

/// Couleur du statut : rouge en retard, vert soldée, discret sinon.
Color debtStatusColor(BuildContext context, DebtStatus status) {
  final scheme = Theme.of(context).colorScheme;
  return switch (status) {
    DebtStatus.overdue => scheme.error,
    DebtStatus.settled => flowColor(context, FlowType.income),
    DebtStatus.active => scheme.onSurfaceVariant,
  };
}

IconData counterpartyIcon(CounterpartyType type) => switch (type) {
      CounterpartyType.individual => Icons.person_outline_rounded,
      CounterpartyType.bank => Icons.account_balance_outlined,
      CounterpartyType.microfinance => Icons.storefront_outlined,
      CounterpartyType.other => Icons.handshake_outlined,
    };

/// Pastille de la contrepartie (personne, banque, microfinance...).
class CounterpartyAvatar extends StatelessWidget {
  const CounterpartyAvatar({super.key, required this.type, required this.lent});

  final CounterpartyType type;
  final bool lent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: lent ? scheme.secondaryContainer : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        counterpartyIcon(type),
        size: 22,
        color: lent ? scheme.onSecondaryContainer : scheme.onPrimaryContainer,
      ),
    );
  }
}

/// « En retard » / « Soldée » : rien pour une dette en cours (pas de bruit inutile).
class DebtStatusBadge extends StatelessWidget {
  const DebtStatusBadge({super.key, required this.status});

  final DebtStatus status;

  @override
  Widget build(BuildContext context) {
    if (status == DebtStatus.active) return const SizedBox.shrink();
    final t = AppStrings.of(context);
    return Text(
      t.debtStatusLabel(status.api),
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: debtStatusColor(context, status),
            fontWeight: FontWeight.w700,
          ),
    );
  }
}
