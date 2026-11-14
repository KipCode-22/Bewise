import 'package:flutter/material.dart';

/// Champ qui ouvre un sélecteur (date, catégorie...) au lieu d'un clavier.
/// Même apparence que AppTextField pour que les formulaires restent homogènes.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.onTap,
    this.value,
    this.icon = Icons.keyboard_arrow_down_rounded,
    this.errorText,
    this.enabled = true,
  });

  final String label;
  final String? value;
  final VoidCallback onTap;
  final IconData icon;
  final String? errorText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: enabled ? onTap : null,
      child: InputDecorator(
        isEmpty: value == null,
        decoration: InputDecoration(
          labelText: label,
          errorText: errorText,
          filled: true,
          fillColor: scheme.surface,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          suffixIcon: Icon(icon, color: scheme.onSurfaceVariant),
          border: border(scheme.outline),
          enabledBorder: border(scheme.outline),
          errorBorder: border(scheme.error),
        ),
        child: Text(value ?? '', style: Theme.of(context).textTheme.bodyLarge),
      ),
    );
  }
}
