import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/presentation/admin_screen.dart';
import '../../features/alerts/presentation/alerts_screen.dart';
import '../../features/analysis/presentation/analysis_screen.dart';
import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/reset_password_screen.dart';
import '../../features/budget/presentation/budget_screen.dart';
import '../../features/categories/presentation/categories_screen.dart';
import '../../features/debts/data/debt.dart';
import '../../features/debts/presentation/debt_detail_screen.dart';
import '../../features/debts/presentation/debt_form_screen.dart';
import '../../features/debts/presentation/debt_strategy_screen.dart';
import '../../features/debts/presentation/debts_question_screen.dart';
import '../../features/debts/presentation/debts_screen.dart';
import '../../features/forecasts/presentation/forecasts_screen.dart';
import '../../features/goals/data/savings_goal.dart';
import '../../features/goals/presentation/goal_detail_screen.dart';
import '../../features/goals/presentation/goal_form_screen.dart';
import '../../features/goals/presentation/goals_screen.dart';
import '../../features/guide/presentation/guide_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/income/presentation/income_screen.dart';
import '../../features/more/presentation/coming_soon_screen.dart';
import '../../features/more/presentation/more_screen.dart';
import '../../features/profile/application/profile_controller.dart';
import '../../features/simulator/presentation/simulator_screen.dart';
import '../../features/profile/presentation/onboarding_screen.dart';
import '../../features/security/presentation/change_password_screen.dart';
import '../../features/security/presentation/two_factor_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/recurring/data/recurring_charge.dart';
import '../../features/recurring/presentation/recurring_charge_form_screen.dart';
import '../../features/recurring/presentation/recurring_charges_screen.dart';
import '../../features/transactions/data/transaction.dart';
import '../../features/transactions/presentation/transaction_form_screen.dart';
import '../../features/transactions/presentation/transactions_screen.dart';
import '../../shared/models/flow_type.dart';
import '../l10n/app_strings.dart';
import '../navigation/app_tab.dart';
import '../navigation/main_shell.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password';
  static const onboarding = '/onboarding';
  static const home = '/';
  static const transactions = '/transactions';
  static const budget = '/budget';
  static const more = '/more';
  static const moreProfile = '/more/profile';
  static const moreSecurity = '/more/profile/security';
  static const morePassword = '/more/profile/password';
  static const moreWallets = '/more/wallets';
  static const moreCategories = '/more/categories';
  static const moreRecurring = '/more/recurring';
  static const moreGoals = '/more/goals';
  static const moreDebts = '/more/debts';
  static const moreAnalysis = '/more/analysis';
  static const moreForecasts = '/more/forecasts';
  static const moreGuide = '/more/guide';
  static const moreIncome = '/more/income';
  static const moreDebtStrategy = '/more/debts/strategy';
  static const moreSimulator = '/more/simulator';
  static const moreAdmin = '/more/admin';
  static const transactionNew = '/transactions/new';
  static const transactionEdit = '/transactions/edit';
  static const recurringNew = '/recurring/new';
  static const recurringEdit = '/recurring/edit';
  static const alerts = '/alerts';
  static const goalNew = '/goals/new';
  static const goalEdit = '/goals/edit';
  static const debtNew = '/debts/new';
  static const debtEdit = '/debts/edit';
  static const debtsQuestion = '/debts-question';
}

/// Le routeur décide seul où envoyer l'utilisateur selon son état :
///   session en cours de vérification -> écran de démarrage
///   déconnecté                       -> écrans publics (connexion, inscription...)
///   connecté, profil incomplet       -> onboarding
///   question des emprunts sans réponse -> « Avez-vous des emprunts en cours ? » (une seule fois)
///   connecté, profil complet         -> accueil (barre du bas : un onglet = une pile d'écrans)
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

    // Première utilisation (et comptes créés avant l'étape 6) : on demande une fois s'il y a des emprunts en cours.
    // Le formulaire de création reste accessible : répondre « oui » l'ouvre.
    if (!profile.value!.debtsQuestionAnswered) {
      return location == Routes.debtsQuestion || location == Routes.debtNew ? null : Routes.debtsQuestion;
    }

    final isTransitional = location == Routes.splash ||
        location == Routes.onboarding ||
        location == Routes.debtsQuestion ||
        publicRoutes.contains(location);
    return isTransitional ? Routes.home : null;
  }

  // Chaque onglet a sa propre pile d'écrans. Le `switch` est exhaustif : ajouter une valeur à
  // AppTab sans lui donner de routes ici ne compile pas.
  List<RouteBase> routesFor(AppTab tab) => switch (tab) {
        AppTab.home => [GoRoute(path: Routes.home, builder: (context, state) => const HomeScreen())],
        AppTab.transactions => [
            GoRoute(path: Routes.transactions, builder: (context, state) => const TransactionsScreen()),
          ],
        AppTab.budget => [GoRoute(path: Routes.budget, builder: (context, state) => const BudgetScreen())],
        AppTab.more => [
            GoRoute(
              path: Routes.more,
              builder: (context, state) => const MoreScreen(),
              routes: [
                GoRoute(
                  path: 'profile',
                  builder: (context, state) => const ProfileScreen(),
                  routes: [
                    GoRoute(path: 'security', builder: (context, state) => const TwoFactorScreen()),
                    GoRoute(path: 'password', builder: (context, state) => const ChangePasswordScreen()),
                  ],
                ),
                GoRoute(path: 'categories', builder: (context, state) => const CategoriesScreen()),
                GoRoute(
                  path: 'wallets',
                  builder: (context, state) {
                    final t = AppStrings.of(context);
                    return ComingSoonScreen(
                      title: t.wallets,
                      message: t.walletsSoon,
                      icon: Icons.account_balance_outlined,
                    );
                  },
                ),
                GoRoute(path: 'recurring', builder: (context, state) => const RecurringChargesScreen()),
                GoRoute(
                  path: 'goals',
                  builder: (context, state) => const GoalsScreen(),
                  routes: [
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => GoalDetailScreen(goalId: state.pathParameters['id']!),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'debts',
                  builder: (context, state) => const DebtsScreen(),
                  routes: [
                    // Route fixe AVANT « :id » : sinon « strategy » serait lu comme un identifiant.
                    GoRoute(path: 'strategy', builder: (context, state) => const DebtStrategyScreen()),
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => DebtDetailScreen(debtId: state.pathParameters['id']!),
                    ),
                  ],
                ),
                GoRoute(path: 'simulator', builder: (context, state) => const SimulatorScreen()),
                GoRoute(path: 'forecasts', builder: (context, state) => const ForecastsScreen()),
                GoRoute(path: 'guide', builder: (context, state) => const GuideScreen()),
                GoRoute(path: 'analysis', builder: (context, state) => const AnalysisScreen()),
                GoRoute(path: 'income', builder: (context, state) => const IncomeScreen()),
                GoRoute(
                  path: 'admin',
                  // Un lien direct ne doit pas ouvrir l'administration à un utilisateur ordinaire.
                  redirect: (context, state) =>
                      ref.read(authControllerProvider).value?.isAdmin == true ? null : Routes.more,
                  builder: (context, state) => const AdminScreen(),
                ),
              ],
            ),
          ],
      };

  final router = GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: redirect,
    routes: [
      GoRoute(path: Routes.splash, builder: (context, state) => const SplashScreen()),
      GoRoute(path: Routes.login, builder: (context, state) => const LoginScreen()),
      GoRoute(path: Routes.register, builder: (context, state) => const RegisterScreen()),
      GoRoute(path: Routes.forgotPassword, builder: (context, state) => const ForgotPasswordScreen()),
      GoRoute(
        path: Routes.resetPassword,
        // L'email saisi sur « Mot de passe oublié » est transmis : pas besoin de le retaper.
        builder: (context, state) => ResetPasswordScreen(email: state.uri.queryParameters['email']),
      ),
      GoRoute(path: Routes.onboarding, builder: (context, state) => const OnboardingScreen()),
      GoRoute(path: Routes.debtsQuestion, builder: (context, state) => const DebtsQuestionScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => MainShell(navigationShell: navigationShell),
        branches: [for (final tab in AppTab.values) StatefulShellBranch(routes: routesFor(tab))],
      ),
      // Les formulaires (plein écran, sans barre du bas) reçoivent leur contexte via `extra` ; sans lui (ex. lien direct), retour à la liste.
      GoRoute(path: Routes.alerts, builder: (context, state) => const AlertsScreen()),
      // `extra` facultatif : un objectif pré-rempli (ex. depuis le simulateur).
      GoRoute(
        path: Routes.goalNew,
        builder: (context, state) => GoalFormScreen(draft: state.extra is GoalDraft ? state.extra! as GoalDraft : null),
      ),
      GoRoute(
        path: Routes.goalEdit,
        redirect: (context, state) => state.extra is SavingsGoal ? null : Routes.moreGoals,
        builder: (context, state) => GoalFormScreen(existing: state.extra! as SavingsGoal),
      ),
      GoRoute(
        path: Routes.debtNew,
        builder: (context, state) =>
            DebtFormScreen(args: state.extra is DebtFormArgs ? state.extra! as DebtFormArgs : const DebtFormArgs()),
      ),
      GoRoute(
        path: Routes.debtEdit,
        redirect: (context, state) => state.extra is Debt ? null : Routes.moreDebts,
        builder: (context, state) => DebtFormScreen(existing: state.extra! as Debt),
      ),
      // `extra` facultatif : une charge pré-remplie (ex. une dépense qui revient, repérée par l'analyse).
      GoRoute(
        path: Routes.recurringNew,
        builder: (context, state) =>
            RecurringChargeFormScreen(draft: state.extra is ChargeDraft ? state.extra! as ChargeDraft : null),
      ),
      GoRoute(
        path: Routes.recurringEdit,
        redirect: (context, state) => state.extra is RecurringCharge ? null : Routes.moreRecurring,
        builder: (context, state) => RecurringChargeFormScreen(existing: state.extra! as RecurringCharge),
      ),
      GoRoute(
        path: Routes.transactionNew,
        // `extra` : le type (dépense ou revenu), ou une opération pré-remplie (ex. depuis le simulateur).
        redirect: (context, state) =>
            state.extra is FlowType || state.extra is TransactionDraft ? null : Routes.transactions,
        builder: (context, state) {
          final extra = state.extra;
          return extra is TransactionDraft
              ? TransactionFormScreen(type: extra.type, draft: extra)
              : TransactionFormScreen(type: extra! as FlowType);
        },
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
