import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/brand.dart';
import '../../shared/widgets/diamond_pattern.dart';
import '../auth/application/auth_controller.dart';
import '../profile/application/profile_controller.dart';

/// Écran affiché pendant la vérification de la session. Si le réseau est coupé, propose de réessayer.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final hero = heroColorOf(context);
    final authFailed = ref.watch(authControllerProvider).hasError;
    final profileFailed = ref.watch(profileControllerProvider).hasError;
    final failed = authFailed || profileFailed;

    return Scaffold(
      backgroundColor: hero,
      body: Stack(
        children: [
          Positioned.fill(child: HeroPattern(base: hero)),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                BrandMark(size: 72, background: Color.lerp(hero, Colors.white, 0.12)),
                const SizedBox(height: 18),
                const Wordmark(size: 38, color: AppColors.mist, accent: AppColors.sun),
                const SizedBox(height: 28),
                if (failed) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Text(
                      t.splashError,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.mist),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.sun, foregroundColor: AppColors.ink),
                    onPressed: () {
                      if (authFailed) {
                        ref.invalidate(authControllerProvider);
                      } else {
                        ref.invalidate(profileControllerProvider);
                      }
                    },
                    child: Text(t.retry),
                  ),
                ] else
                  const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(strokeWidth: 2.6, color: AppColors.sun),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
