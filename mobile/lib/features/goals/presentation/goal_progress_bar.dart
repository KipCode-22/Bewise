import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/utils/formatters.dart';

/// Barre de progression d'un objectif (0 à 100 %). Un peu d'avance visuelle est donnée dès le premier franc.
class GoalProgressBar extends StatelessWidget {
  const GoalProgressBar({super.key, required this.percent, this.color});

  final double percent;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context);
    final fraction = percent <= 0 ? 0.0 : math.max((percent / 100).clamp(0.0, 1.0).toDouble(), 0.02);

    return Semantics(
      value: formatPct(percent, locale),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: scheme.outline)),
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: fraction,
                child: ColoredBox(color: color ?? scheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
