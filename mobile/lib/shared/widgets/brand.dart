import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Symbole beWise : un losange « soleil » dans un carré arrondi.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 48, this.background});

  final double size;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = background ?? scheme.primary;
    final diamond = size * 0.46;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * 0.3)),
      alignment: Alignment.center,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: math.pi / 4,
            child: Container(
              width: diamond,
              height: diamond,
              decoration: BoxDecoration(
                color: AppColors.sun,
                borderRadius: BorderRadius.circular(size * 0.07),
              ),
            ),
          ),
          Transform.rotate(
            angle: math.pi / 4,
            child: Container(
              width: diamond * 0.38,
              height: diamond * 0.38,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * 0.03)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Logotype : « be » en léger, « Wise » en gras.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, required this.size, required this.color, required this.accent});

  final double size;
  final Color color;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'beWise',
      child: ExcludeSemantics(
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'be', style: TextStyle(fontWeight: FontWeight.w300, color: color)),
              TextSpan(text: 'Wise', style: TextStyle(fontWeight: FontWeight.w800, color: accent)),
            ],
          ),
          style: TextStyle(fontSize: size, letterSpacing: -0.6, height: 1),
        ),
      ),
    );
  }
}
