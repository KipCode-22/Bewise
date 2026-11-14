import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/reset_password_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/profile/application/profile_controller.dart';
import '../../features/profile/presentation/onboarding_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/transactions/data/transaction.dart';
import '../../features/transactions/presentation/transaction_form_screen.dart';
import '../../features/transactions/presentation/transactions_screen.dart';
import '../../shared/models/flow_type.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password';
  static const onboarding = '/onboarding';
  static const home = '/';
  static const transactions = '/transactions';
  static const transactionNew = '/transactions/new';
  static const transactionEdit = '/transactions/edit';
}

/// Le routeur décide seul où envoyer l'utilisateur selon son état :
///   session en cours de vérification -> écran de démarrage
///   déconnecté                       -> écrans publics (connexion, inscription...)
///   connecté, profil incomplet       -> onboarding
///   connecté, profil complet         -> accueil
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, __) => refresh.value++);
  ref.listen(profileControllerProvider, (_, __) => refresh.value++);

  const publicRoutes = {Routes.login, Routes.register, Routes.forgotPassword, Routes.resetPassword};

  String? redirect(BuildContext context, GoRouterState state) {
    final location = state.matchedLocation;
    final auth = ref.read(authControllerProvider);

    if (auth.isLoading || auth.hasError) {
      return location == Routes.splash ? null : Routes.splash;
    }

    if (auth.value == null) {
      return publicRoutes.contains(location) ? null : Routes.login;
    }

    final profile = ref.read(profileControllerProvider);
    if (profile.isLoading || profile.hasError || profile.value == null) {
      return location == Routes.splash ? null : Routes.splash;
    }

    if (!profile.value!.onboardingCompleted) {
      return location == Routes.onboarding ? null : Routes.onboarding;
    }

    final isTransitional =
        location == Routes.splash || location == Routes.onboarding || publicRoutes.contains(location);
    return isTransitional ? Routes.home : null;
  }

  final router = GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: redirect,
    routes: [
      GoRoute(path: Routes.splash, builder: (context, state) => const SplashScreen()),
      GoRoute(path: Routes.login, builder: (context, state) => const LoginScreen()),
      GoRoute(path: Routes.register, builder: (context, state) => const RegisterScreen()),
      GoRoute(path: Routes.forgotPassword, builder: (context, state) => const ForgotPasswordScreen()),
      GoRoute(path: Routes.resetPassword, builder: (context, state) => const ResetPasswordScreen()),
      GoRoute(path: Routes.onboarding, builder: (context, state) => const OnboardingScreen()),
      GoRoute(path: Routes.home, builder: (context, state) => const HomeScreen()),
      GoRoute(path: Routes.transactions, builder: (context, state) => const TransactionsScreen()),
      // Les formulaires reçoivent leur contexte via `extra` ; sans lui (ex. lien direct), retour à la liste.
      GoRoute(
        path: Routes.transactionNew,
        redirect: (context, state) => state.extra is FlowType ? null : Routes.transactions,
        builder: (context, state) => TransactionFormScreen(type: state.extra! as FlowType),
      ),
      GoRoute(
        path: Routes.transactionEdit,
        redirect: (context, state) => state.extra is Transaction ? null : Routes.transactions,
        builder: (context, state) {
          final transaction = state.extra! as Transaction;
          return TransactionFormScreen(type: transaction.type, existing: transaction);
        },
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});
