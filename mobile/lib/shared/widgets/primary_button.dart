import 'package:flutter/material.dart';

/// Bouton principal pleine largeur. Pendant le chargement, il garde sa couleur et ignore les appuis.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed == null ? null : (loading ? () {} : onPressed),
        child: loading
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: scheme.onPrimary),
              )
            : Text(label),
      ),
    );
  }
}
