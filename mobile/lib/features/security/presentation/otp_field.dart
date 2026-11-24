import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/app_text_field.dart';

/// Champ du code à 6 chiffres de l'application d'authentification.
class OtpField extends StatelessWidget {
  const OtpField({super.key, required this.controller, this.onSubmitted, this.autofocus = true, this.errorText});

  final TextEditingController controller;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final String? errorText;

  static bool isComplete(String value) => RegExp(r'^\d{6}$').hasMatch(value.trim());

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    return AppTextField(
      controller: controller,
      label: t.otpLabel,
      hint: '123456',
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      autofillHints: const [AutofillHints.oneTimeCode],
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
      autofocus: autofocus,
      errorText: errorText,
      onSubmitted: onSubmitted,
      validator: (v) => isComplete(v ?? '') ? null : t.otpRequired,
    );
  }
}
