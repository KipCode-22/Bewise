import 'package:flutter/material.dart';

/// Message d'erreur en ligne : dit ce qui s'est passé, sans jargon.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Color.lerp(scheme.surface, scheme.error, 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Color.lerp(scheme.surface, scheme.error, 0.45)!),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: scheme.error, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(message, style: TextStyle(color: scheme.onSurface))),
          ],
        ),
      ),
    );
  }
}
