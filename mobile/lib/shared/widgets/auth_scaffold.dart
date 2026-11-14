import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'brand.dart';
import 'diamond_pattern.dart';

/// Structure commune des écrans d'accès : bandeau de marque (vert profond + motif de losanges)
/// et feuille arrondie qui porte le formulaire. Le bandeau se réduit quand le clavier est ouvert.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hero = heroColorOf(context);
    final compact = MediaQuery.viewInsetsOf(context).bottom > 0;
    final t = AppStrings.of(context);

    return Scaffold(
      backgroundColor: hero,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Stack(
              children: [
                Positioned.fill(child: HeroPattern(base: hero)),
                SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(24, 20, 24, compact ? 22 : 40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            BrandMark(size: compact ? 34 : 44, background: Color.lerp(hero, Colors.white, 0.12)),
                            const SizedBox(width: 12),
                            Wordmark(size: compact ? 24 : 30, color: AppColors.mist, accent: AppColors.sun),
                          ],
                        ),
                        if (!compact) ...[
                          const SizedBox(height: 20),
                          Text(
                            t.tagline,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: Color.lerp(hero, AppColors.mist, 0.85),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: SafeArea(
                  top: false,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: SingleChildScrollView(
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(title, style: theme.textTheme.headlineSmall),
                            const SizedBox(height: 8),
                            Text(
                              subtitle,
                              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 24),
                            ...children,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
