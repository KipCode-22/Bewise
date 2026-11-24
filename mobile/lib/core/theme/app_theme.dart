import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// Active la police de marque (Sora, embarquée dans assets/google_fonts : aucun téléchargement).
/// Les tests la désactivent pour aller plus vite ; fonts_test.dart vérifie qu'elle est bien embarquée.
final brandFontsProvider = Provider<bool>((ref) => true);

/// Couleur du bandeau d'en-tête de la marque (vert profond, plus sombre en mode nuit).
Color heroColorOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? AppColors.nightHero : AppColors.forest;

class AppTheme {
  static ThemeData light({bool brandFonts = true}) => _build(Brightness.light, brandFonts);
  static ThemeData dark({bool brandFonts = true}) => _build(Brightness.dark, brandFonts);

  static ThemeData _build(Brightness brightness, bool brandFonts) {
    final light = brightness == Brightness.light;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: light ? AppColors.forest : AppColors.nightPrimary,
      onPrimary: light ? Colors.white : AppColors.nightBg,
      primaryContainer: light ? AppColors.mint : const Color(0xFF173A31),
      onPrimaryContainer: light ? AppColors.forestDeep : AppColors.nightInk,
      secondary: light ? AppColors.sun : AppColors.nightSun,
      onSecondary: light ? AppColors.ink : AppColors.nightBg,
      secondaryContainer: light ? AppColors.sunSoft : const Color(0xFF3A2F12),
      onSecondaryContainer: light ? const Color(0xFF5A3F00) : AppColors.nightSun,
      error: light ? AppColors.danger : const Color(0xFFFFB4AB),
      onError: light ? Colors.white : const Color(0xFF690005),
      surface: light ? AppColors.paper : AppColors.nightSurface,
      onSurface: light ? AppColors.ink : AppColors.nightInk,
      onSurfaceVariant: light ? AppColors.inkSoft : AppColors.nightInkSoft,
      outline: light ? AppColors.line : AppColors.nightLine,
      outlineVariant: light ? AppColors.line : AppColors.nightLine,
    );

    final base = ThemeData(brightness: brightness, useMaterial3: true).textTheme.apply(
          bodyColor: scheme.onSurface,
          displayColor: scheme.onSurface,
        );

    // Deux voix typographiques : Sora (géométrique, affirmée) pour les titres et les montants,
    // la police système pour le texte courant (lisibilité maximale sur tout téléphone).
    TextStyle? display(TextStyle? style) => brandFonts ? GoogleFonts.sora(textStyle: style) : style;

    final textTheme = base.copyWith(
      headlineLarge: display(base.headlineLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.1)),
      headlineMedium: display(base.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.6, height: 1.15)),
      headlineSmall: display(base.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4, height: 1.2)),
      titleLarge: display(base.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2)),
      titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      bodyLarge: base.bodyLarge?.copyWith(height: 1.45),
      bodyMedium: base.bodyMedium?.copyWith(height: 1.45),
      labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    );

    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: light ? AppColors.mist : AppColors.nightBg,
      textTheme: textTheme,
      dividerColor: scheme.outlineVariant,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 54),
          shape: shape,
          textStyle: textTheme.labelLarge?.copyWith(fontSize: 16),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 54),
          shape: shape,
          side: BorderSide(color: scheme.outline),
          textStyle: textTheme.labelLarge?.copyWith(fontSize: 16),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: shape,
          textStyle: textTheme.labelLarge,
        ),
      ),
    );
  }
}
