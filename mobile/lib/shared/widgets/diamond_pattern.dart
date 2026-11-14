import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Motif de losanges (inspiré des tissus et vanneries d'Afrique centrale) : la signature visuelle de beWise.
/// Utilisé avec retenue : en-tête des écrans d'accès et carte du solde, nulle part ailleurs.
class DiamondPatternPainter extends CustomPainter {
  DiamondPatternPainter({required this.lineColor, required this.accent});

  final Color lineColor;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 36.0;
    final line = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final dot = Paint()..color = accent;

    var row = 0;
    for (double y = 0; y < size.height + cell; y += cell / 2) {
      final shift = row.isEven ? 0.0 : cell / 2;
      for (double x = -cell; x < size.width + cell; x += cell) {
        final c = Offset(x + shift, y);
        final path = Path()
          ..moveTo(c.dx, c.dy - cell / 2)
          ..lineTo(c.dx + cell / 2, c.dy)
          ..lineTo(c.dx, c.dy + cell / 2)
          ..lineTo(c.dx - cell / 2, c.dy)
          ..close();
        canvas.drawPath(path, line);
        // Un losange plein de temps en temps : rythme, sans bruit.
        if (row % 6 == 3 && ((x / cell).round() % 4 == 0)) {
          canvas.drawCircle(c, 2.4, dot);
        }
      }
      row++;
    }
  }

  @override
  bool shouldRepaint(DiamondPatternPainter old) => old.lineColor != lineColor || old.accent != accent;
}

/// Fond à motif qui s'estompe vers le bas. À placer dans un Stack (Positioned.fill).
class HeroPattern extends StatelessWidget {
  const HeroPattern({super.key, required this.base});

  final Color base;

  @override
  Widget build(BuildContext context) {
    final line = Color.lerp(base, Colors.white, 0.10)!;
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: DiamondPatternPainter(lineColor: line, accent: AppColors.sun)),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [base.withAlpha(0), base],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
