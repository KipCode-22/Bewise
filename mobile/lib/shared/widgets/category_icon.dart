import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../models/flow_type.dart';

/// Couleur « sémantique » d'un montant : vert pour un revenu, rouge pour une dépense.
/// Réservée aux montants et à leurs pastilles, jamais à la décoration.
Color flowColor(BuildContext context, FlowType type) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  if (type == FlowType.income) return dark ? AppColors.nightPrimary : AppColors.income;
  return dark ? const Color(0xFFFF8F98) : AppColors.expense;
}

IconData categoryIcon(String? code, FlowType type) {
  switch (code) {
    case 'food':
      return Icons.restaurant_outlined;
    case 'transport':
      return Icons.directions_bus_outlined;
    case 'housing':
      return Icons.home_outlined;
    case 'utilities':
      return Icons.bolt_outlined;
    case 'communication':
      return Icons.phone_android_outlined;
    case 'health':
      return Icons.medical_services_outlined;
    case 'education':
      return Icons.school_outlined;
    case 'subscriptions':
      return Icons.autorenew_rounded;
    case 'bills':
      return Icons.receipt_long_outlined;
    case 'leisure':
      return Icons.celebration_outlined;
    case 'debt_repayment':
      return Icons.account_balance_outlined;
    case 'other_expense':
      return Icons.shopping_bag_outlined;
    case 'salary':
      return Icons.payments_outlined;
    case 'scholarship':
      return Icons.redeem_outlined;
    case 'family_support':
      return Icons.family_restroom_outlined;
    case 'business':
      return Icons.storefront_outlined;
    case 'side_activity':
      return Icons.handyman_outlined;
    case 'other_income':
      return Icons.savings_outlined;
    default:
      return type == FlowType.income ? Icons.south_west_rounded : Icons.sell_outlined;
  }
}

/// Pastille arrondie avec l'icône de la catégorie.
class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, required this.code, required this.type, this.size = 44});

  final String? code;
  final FlowType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = flowColor(context, type);
    final surface = Theme.of(context).colorScheme.surface;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Color.lerp(surface, color, 0.14),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      alignment: Alignment.center,
      child: Icon(categoryIcon(code, type), color: color, size: size * 0.5),
    );
  }
}
