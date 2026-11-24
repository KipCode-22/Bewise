import 'package:flutter/widgets.dart';

import '../network/api_exception.dart';

/// Textes de l'application en français et en anglais.
///
/// Approche volontairement légère (aucune génération de code) pour démarrer.
/// Si le nombre de textes explose, on migrera vers les fichiers ARB de Flutter (gen-l10n).
class AppStrings {
  const AppStrings(this.locale);

  final Locale locale;

  static AppStrings of(BuildContext context) => AppStrings(Localizations.localeOf(context));

  bool get _en => locale.languageCode == 'en';
  String _t(String fr, String en) => _en ? en : fr;

  // Général
  String get appName => 'beWise';
  String get tagline => _t('Votre argent, en toute clarté.', 'Your money, made clear.');
  String get retry => _t('Réessayer', 'Retry');
  String get splashError => _t(
        'Impossible de charger vos données. Vérifiez votre connexion.',
        "We couldn't load your data. Check your connection.",
      );

  // Connexion
  String get loginTitle => _t('Content de vous revoir', 'Good to see you again');
  String get loginSubtitle => _t('Connectez-vous pour retrouver votre budget.', 'Sign in to pick up where you left off.');
  String get email => _t('Adresse email', 'Email address');
  String get password => _t('Mot de passe', 'Password');
  String get showPassword => _t('Afficher le mot de passe', 'Show password');
  String get hidePassword => _t('Masquer le mot de passe', 'Hide password');
  String get forgotPasswordLink => _t('Mot de passe oublié ?', 'Forgot password?');
  String get signIn => _t('Se connecter', 'Sign in');
  String get noAccount => _t('Pas encore de compte ?', 'New here?');
  String get createAccount => _t('Créer un compte', 'Create account');

  // Inscription
  String get registerTitle => _t('Créez votre espace', 'Create your space');
  String get registerSubtitle => _t("Moins d'une minute pour démarrer.", 'It takes less than a minute.');
  String get confirmPassword => _t('Confirmer le mot de passe', 'Confirm password');
  String get passwordHint => _t('8 caractères minimum', 'At least 8 characters');
  String get haveAccount => _t('Déjà inscrit ?', 'Already registered?');
  String get strengthWeak => _t('Faible', 'Weak');
  String get strengthMedium => _t('Correct', 'Fair');
  String get strengthStrong => _t('Solide', 'Strong');

  // Mot de passe oublié / réinitialisation
  String get forgotTitle => _t('Mot de passe oublié', 'Forgot your password?');
  String get forgotSubtitle => _t(
        'Indiquez votre email pour recevoir un lien de réinitialisation.',
        "Enter your email and we'll send you a reset link.",
      );
  String get sendLink => _t('Recevoir un code', 'Get a code');
  String get forgotSentTitle => _t('Demande envoyée', 'Request sent');
  String get forgotSentBody => _t(
        "Si un compte existe pour cet email, un code à 6 chiffres vient d'y être envoyé. Il est valable 30 minutes "
            "(pensez à regarder dans les courriers indésirables).",
        'If an account exists for this email, a 6-digit code has just been sent to it. It is valid for 30 minutes '
            '(check your spam folder too).',
      );
  String get haveCode => _t("J'ai déjà un code", 'I already have a code');
  String get enterCode => _t('Saisir le code', 'Enter the code');
  String get resendCode => _t('Recevoir un nouveau code', 'Get a new code');
  String get resetCodeInvalid => _t('Saisissez les 6 chiffres du code', 'Enter the 6 digits of the code');
  String get backToLogin => _t('Retour à la connexion', 'Back to sign in');
  String get resetTitle => _t('Nouveau mot de passe', 'New password');
  String get resetSubtitle => _t(
        'Saisissez le code à 6 chiffres reçu par email, puis choisissez un nouveau mot de passe.',
        'Enter the 6-digit code you received by email, then choose a new password.',
      );
  String get resetCode => _t('Code à 6 chiffres', '6-digit code');
  String get newPassword => _t('Nouveau mot de passe', 'New password');
  String get resetAction => _t('Mettre à jour le mot de passe', 'Update password');
  String get resetDoneTitle => _t('Mot de passe mis à jour', 'Password updated');
  String get resetDoneBody => _t('Vous pouvez maintenant vous connecter.', 'You can now sign in.');

  // Validation des formulaires
  String get emailRequired => _t('Saisissez votre adresse email', 'Enter your email address');
  String get emailInvalid => _t('Adresse email invalide', 'Invalid email address');
  String get passwordRequired => _t('Saisissez votre mot de passe', 'Enter your password');
  String get passwordTooShort => _t('8 caractères minimum', 'At least 8 characters');
  String get passwordsDontMatch => _t('Les mots de passe ne correspondent pas', "Passwords don't match");
  String get fieldRequired => _t('Ce champ est obligatoire', 'This field is required');

  // Erreurs de l'API
  String get errInvalidCredentials => _t('Email ou mot de passe incorrect.', 'Incorrect email or password.');
  String get errEmailTaken => _t('Un compte existe déjà avec cet email.', 'An account already exists with this email.');
  String get errAccountDisabled => _t('Ce compte est désactivé.', 'This account has been disabled.');
  String get errInvalidReset => _t(
        'Code incorrect ou expiré. Vérifiez l\'email et le code, ou demandez un nouveau code.',
        'Incorrect or expired code. Check the email and the code, or ask for a new code.',
      );
  String get errInvalidData => _t('Certaines informations sont invalides.', 'Some information is invalid.');
  String get errNetwork => _t(
        'Connexion impossible. Vérifiez votre réseau et réessayez.',
        "Can't connect. Check your network and try again.",
      );
  String get errGeneric => _t('Une erreur est survenue. Réessayez.', 'Something went wrong. Please try again.');

  String tooManyAttempts(Duration? wait) {
    final minutes = wait == null ? null : (wait.inSeconds / 60).ceil();
    return minutes == null
        ? _t('Trop de tentatives. Réessayez dans quelques minutes.', 'Too many attempts. Try again in a few minutes.')
        : _t(
            'Trop de tentatives. Réessayez dans $minutes min.',
            'Too many attempts. Try again in $minutes min.',
          );
  }

  String get errOtpInvalid => _t('Code de vérification incorrect.', 'Incorrect verification code.');

  String apiError(ApiException e) {
    if (e.isNetwork) return errNetwork;
    if (e.statusCode == 429) return tooManyAttempts(e.retryAfter);
    if (e.code == 'OTP_INVALID') return errOtpInvalid;
    switch (e.statusCode) {
      case 400:
        return errInvalidReset;
      case 401:
        return errInvalidCredentials;
      case 403:
        return errAccountDisabled;
      case 409:
        return errEmailTaken;
      case 422:
        return errInvalidData;
      default:
        return errGeneric;
    }
  }

  // Onboarding
  String stepLabel(int step, int total) => _t('Étape $step sur $total', 'Step $step of $total');
  String get situationTitle => _t('Quelle est votre situation ?', 'What is your situation?');
  String get situationSubtitle => _t(
        'Cela nous aide à adapter les questions sur vos revenus.',
        'This helps us tailor the questions about your income.',
      );
  String get balanceTitle => _t("Combien avez-vous aujourd'hui ?", 'How much do you have today?');
  String get balanceSubtitle => _t(
        'Espèces, Mobile Money et banque réunis. Vous pourrez le corriger plus tard.',
        'Cash, mobile money and bank combined. You can correct it later.',
      );
  String get balanceLabel => _t('Solde de départ', 'Starting balance');
  String get balanceDateLabel => _t('À la date du', 'As of');
  String get amountInvalid => _t('Montant invalide', 'Invalid amount');
  String get incomeTitle => _t('Quand attendez-vous votre prochain revenu ?', 'When do you expect your next income?');
  String get incomeSubtitle => _t(
        'Facultatif. Cela permet de calculer ce que vous pouvez dépenser par jour.',
        'Optional. It lets us work out what you can spend per day.',
      );
  String get pickDate => _t('Choisir une date', 'Pick a date');
  String get noIncomeDate => _t('Je ne sais pas / pas de revenu régulier', "I don't know / no regular income");
  String get next => _t('Continuer', 'Continue');
  String get back => _t('Retour', 'Back');
  String get finish => _t('Terminer', 'Finish');
  String get languageLabel => _t('Langue', 'Language');

  String situationLabel(String code) {
    switch (code) {
      case 'STUDENT':
        return _t('Étudiant(e)', 'Student');
      case 'EMPLOYEE':
        return _t('Salarié(e)', 'Employee');
      case 'ENTREPRENEUR':
        return _t('Entrepreneur / commerçant(e)', 'Entrepreneur / trader');
      case 'FREELANCE':
        return _t('Indépendant(e) / freelance', 'Self-employed / freelance');
      case 'UNEMPLOYED':
        return _t('Sans emploi', 'Unemployed');
      default:
        return _t('Autre situation', 'Other situation');
    }
  }

  // Accueil
  String hello(String name) => _t('Bonjour, $name', 'Hello, $name');
  String get startBalance => _t('Solde de départ', 'Starting balance');
  String asOf(String date) => _t('au $date', 'as of $date');
  String nextIncomeIn(int days) {
    if (days <= 0) return _t("Prochain revenu : aujourd'hui", 'Next income: today');
    if (days == 1) return _t('Prochain revenu : demain', 'Next income: tomorrow');
    return _t('Prochain revenu dans $days jours', 'Next income in $days days');
  }

  String get soonTitle => _t('Bientôt dans beWise', 'Coming soon to beWise');
  String get soonBody => _t(
        'Vos revenus, vos dépenses et vos objectifs arriveront dans les prochaines étapes.',
        'Your income, spending and goals are coming in the next steps.',
      );
  String get signOut => _t('Se déconnecter', 'Sign out');

  // ---------------------------------------------------------------- Opérations (étape 3B)
  String get today => _t("Aujourd'hui", 'Today');
  String get yesterday => _t('Hier', 'Yesterday');
  String get add => _t('Ajouter', 'Add');
  String get addSheetTitle => _t('Que voulez-vous ajouter ?', 'What would you like to add?');
  String get addExpense => _t('Une dépense', 'An expense');
  String get addExpenseSubtitle => _t('Ce que vous venez de payer', 'Something you just paid for');
  String get addIncome => _t('Un revenu', 'Income');
  String get addIncomeSubtitle => _t("De l'argent reçu ou attendu", 'Money received or expected');

  String get operationsTitle => _t('Opérations', 'Transactions');
  String operationsCount(int count) => _en
      ? (count == 1 ? '1 transaction' : '$count transactions')
      : (count == 1 ? '1 opération' : '$count opérations');
  String get searchHint => _t('Rechercher une opération', 'Search transactions');
  String get filterAll => _t('Tout', 'All');
  String get filterExpenses => _t('Dépenses', 'Expenses');
  String get filterIncomes => _t('Revenus', 'Income');
  String get periodAll => _t('Toute la période', 'All time');
  String get periodMonth => _t('Ce mois-ci', 'This month');
  String get periodWeek => _t('7 derniers jours', 'Last 7 days');
  String get periodCustom => _t('Choisir les dates', 'Pick dates');
  String get categoryFilter => _t('Catégorie', 'Category');
  String get allCategories => _t('Toutes les catégories', 'All categories');
  String get clearFilters => _t('Effacer les filtres', 'Clear filters');
  String get noResultsTitle => _t('Aucun résultat', 'No results');
  String get noResultsBody => _t("Essayez d'autres mots ou retirez un filtre.", 'Try other words or remove a filter.');
  String get emptyRecentTitle => _t("Aucune opération pour l'instant", 'No transactions yet');
  String get emptyRecentBody => _t(
        'Ajoutez votre première dépense ou votre premier revenu avec le bouton « Ajouter ».',
        'Add your first expense or income with the “Add” button.',
      );
  String get loadError => _t("Impossible de charger les opérations.", "Couldn't load your transactions.");
  String get categoriesError => _t("Impossible de charger les catégories.", "Couldn't load the categories.");
  String get expectedBadge => _t('Attendu', 'Expected');
  String get expenseFallbackTitle => _t('Dépense', 'Expense');
  String get incomeFallbackTitle => _t('Revenu', 'Income');

  String paymentLabel(String code) {
    switch (code) {
      case 'CASH':
        return _t('Espèces', 'Cash');
      case 'MOBILE_MONEY':
        return 'Mobile Money';
      case 'BANK':
        return _t('Banque', 'Bank');
      case 'CARD':
        return _t('Carte', 'Card');
      default:
        return _t('Autre', 'Other');
    }
  }

  // Suppression
  String get delete => _t('Supprimer', 'Delete');
  String get cancel => _t('Annuler', 'Cancel');
  String get deleteConfirmTitle => _t('Supprimer cette opération ?', 'Delete this transaction?');
  String get deleteConfirmBody => _t(
        'Elle sera retirée de votre historique et votre solde sera recalculé.',
        'It will be removed from your history and your balance will be recalculated.',
      );
  String get deletedMessage => _t('Opération supprimée', 'Transaction deleted');

  String transactionError(ApiException e) {
    if (e.isNetwork) return errNetwork;
    switch (e.statusCode) {
      case 404:
        return _t("Cette opération n'existe plus.", 'This transaction no longer exists.');
      case 422:
        return errInvalidData;
      default:
        return errGeneric;
    }
  }

  // Formulaire
  String get newExpenseTitle => _t('Nouvelle dépense', 'New expense');
  String get newIncomeTitle => _t('Nouveau revenu', 'New income');
  String get editExpenseTitle => _t('Modifier la dépense', 'Edit expense');
  String get editIncomeTitle => _t('Modifier le revenu', 'Edit income');
  String get amountLabel => _t('Montant', 'Amount');
  String get amountPositive => _t('Saisissez un montant supérieur à 0', 'Enter an amount above 0');
  String get categoryLabel => _t('Catégorie', 'Category');
  String get categoryRequired => _t('Choisissez une catégorie', 'Choose a category');
  String get noCategory => _t('Sans catégorie', 'No category');
  String get dateLabel => _t('Date', 'Date');
  String get descriptionLabel => _t('Description (facultatif)', 'Description (optional)');
  String get sourceLabel => _t('Source (facultatif)', 'Source (optional)');
  String get sourceHint => _t('Salaire, client, famille…', 'Salary, client, family…');
  String get paymentMethodLabel => _t('Moyen de paiement', 'Payment method');
  String get paymentNone => _t('Non précisé', 'Not specified');
  String get expectedTitle => _t('Revenu attendu, pas encore reçu', 'Expected income, not received yet');
  String get expectedSubtitle => _t(
        "Il ne compte pas dans votre solde tant que vous ne l'avez pas confirmé.",
        "It isn't counted in your balance until you confirm it.",
      );
  String get save => _t('Enregistrer', 'Save');
  String get savedMessage => _t('Opération enregistrée', 'Transaction saved');

  // Accueil (solde calculé)
  String get currentBalance => _t('Solde actuel', 'Current balance');
  String get receivedLabel => _t('Reçu', 'Received');
  String get spentLabel => _t('Dépensé', 'Spent');
  String expectedNote(String amount) => _t('+ $amount attendus, non comptés', '+ $amount expected, not counted');
  String get recentTitle => _t('Dernières opérations', 'Latest transactions');
  String get seeAll => _t('Tout voir', 'See all');

  // Noms des catégories communes (le serveur fournit un code stable : "food", "salary"...).
  String categoryName(String? code, String fallback) {
    final names = _categoryNames[code];
    if (names == null) return fallback;
    return _en ? names.$2 : names.$1;
  }

  static const _categoryNames = <String, (String, String)>{
    'food': ('Alimentation', 'Food'),
    'transport': ('Transport', 'Transport'),
    'housing': ('Logement et loyer', 'Housing and rent'),
    'utilities': ('Électricité et eau', 'Electricity and water'),
    'communication': ('Communication', 'Communication'),
    'health': ('Santé', 'Health'),
    'education': ('Éducation et scolarité', 'Education and school fees'),
    'subscriptions': ('Abonnements', 'Subscriptions'),
    'bills': ('Factures', 'Bills'),
    'leisure': ('Loisirs', 'Leisure'),
    'debt_repayment': ('Remboursements', 'Debt repayments'),
    'other_expense': ('Achats divers', 'Other purchases'),
    'salary': ('Salaire', 'Salary'),
    'scholarship': ('Bourse ou allocation', 'Scholarship or allowance'),
    'family_support': ('Aide familiale', 'Family support'),
    'business': ('Activité commerciale ou indépendante', 'Business or self-employment'),
    'side_activity': ('Activité secondaire', 'Side activity'),
    'other_income': ('Autres revenus', 'Other income'),
  };

  // ---------------------------------------------------------------- Tableau de bord (étape 4)
  String get previousMonth => _t('Mois précédent', 'Previous month');
  String get nextMonth => _t('Mois suivant', 'Next month');
  String get dashboardError => _t('Impossible de charger le tableau de bord.', "Couldn't load the dashboard.");

  String get budgetTitle => _t('Budget du jour (estimation)', 'Daily budget (estimate)');
  String get perDayLabel => _t('par jour jusqu\'au prochain revenu', 'per day until your next income');
  String budgetDays(int days) => _en
      ? (days == 1 ? '1 day until your next income' : '$days days until your next income')
      : (days == 1 ? '1 jour avant votre prochain revenu' : '$days jours avant votre prochain revenu');
  String budgetAvailable(String amount) => _t('Disponible : $amount', 'Available: $amount');
  String get budgetNote => _t(
        'Estimation indicative : les charges à venir et les sommes réservées ne sont pas encore prises en compte.',
        'Indicative estimate: upcoming bills and reserved money are not taken into account yet.',
      );
  String get budgetNoDate => _t(
        'Indiquez la date de votre prochain revenu pour estimer ce que vous pouvez dépenser chaque jour.',
        'Tell us when your next income arrives to estimate what you can spend each day.',
      );
  String get budgetDatePassed => _t(
        'La date de votre prochain revenu est dépassée. Mettez-la à jour pour recalculer votre budget.',
        'Your next income date has passed. Update it to recalculate your budget.',
      );
  String get budgetExhausted => _t(
        'Il ne reste plus de budget avant votre prochain revenu.',
        'There is no budget left before your next income.',
      );
  String get setIncomeDate => _t('Choisir la date', 'Pick the date');
  String get updateIncomeDate => _t('Mettre à jour la date', 'Update the date');

  String get monthResult => _t('Bilan du mois', 'Month result');
  String get noActivityMonth => _t('Aucune opération ce mois-ci.', 'No transactions this month.');
  String comparisonLine(String label, String pct, String month) =>
      _t('$label : $pct par rapport à $month', '$label: $pct compared with $month');
  String get categoriesTitle => _t("Où va votre argent", 'Where your money goes');
  String get noExpensesMonth => _t('Aucune dépense ce mois-ci.', 'No spending this month.');
  String get showAll => _t('Tout afficher', 'Show all');
  String get showLess => _t('Réduire', 'Show less');
  String get dailyTitle => _t('Jour après jour', 'Day by day');
  String get dailyChartLabel => _t(
        'Graphique des revenus et des dépenses de chaque jour du mois',
        'Chart of income and spending for each day of the month',
      );

  // ---------------------------------------------------------------- Navigation (étape 4B)
  String get tabHome => _t('Accueil', 'Home');
  String get tabTransactions => _t('Transactions', 'Transactions');
  String get tabBudget => _t('Budget', 'Budget');
  String get tabMore => _t('Plus', 'More');

  String get profileSettings => _t('Profil et paramètres', 'Profile and settings');
  String get wallets => _t('Portefeuilles', 'Wallets');
  String get manageCategories => _t('Catégories', 'Categories');
  String get recurringCharges => _t('Charges récurrentes', 'Recurring bills');
  String get savingsGoals => _t("Objectifs d'épargne", 'Savings goals');
  String get simulator => _t('Simulateur', 'Simulator');
  String get administration => _t('Administration', 'Administration');
  String get soonBadge => _t('Bientôt', 'Soon');
  String get signOutConfirmTitle => _t('Se déconnecter ?', 'Sign out?');
  String get signOutConfirmBody => _t(
        'Vous devrez vous reconnecter pour retrouver votre budget.',
        "You'll need to sign in again to get back to your budget.",
      );

  String get comingSoonTitle => _t('Bientôt disponible', 'Coming soon');
  String get walletsSoon => _t(
        "Pour l'instant, beWise gère un seul portefeuille : tout votre argent est additionné dans votre solde. Plusieurs portefeuilles (espèces, Mobile Money, banque) viendront plus tard.",
        'For now, beWise manages a single wallet: all your money is added up in your balance. Several wallets (cash, mobile money, bank) will come later.',
      );

  // Profil et paramètres
  String get nameLabel => _t('Nom (facultatif)', 'Name (optional)');
  String get nameHint => _t('Comment doit-on vous appeler ?', 'What should we call you?');
  String get accountEmail => _t('Adresse email', 'Email address');
  String get languageSetting => _t("Langue de l'application", 'App language');
  String get currencySetting => _t('Devise', 'Currency');
  String get nextIncomeSetting => _t('Date du prochain revenu', 'Next income date');
  String get notSet => _t('Non renseignée', 'Not set');
  String get profileSaved => _t('Profil enregistré', 'Profile saved');

  String actionError(ApiException e) {
    if (e.isNetwork) return errNetwork;
    return e.statusCode == 422 ? errInvalidData : errGeneric;
  }

  // Budget
  String get budgetHowTitle => _t('Comment est-il calculé ?', 'How is it calculated?');
  String get budgetCharges => _t('Charges à venir', 'Upcoming bills');
  String get budgetReserved => _t('Sommes réservées', 'Reserved money');
  String get notYetManaged => _t('pas encore gérées', 'not managed yet');
  String get budgetAvailableRow => _t('Disponible', 'Available');
  String get budgetDaysRow => _t('Jours restants', 'Days left');
  String get budgetPerDayRow => _t('Par jour', 'Per day');
  String get budgetFormula => _t(
        "Disponible = solde − charges à venir − échéances de dettes − sommes réservées. Par jour = disponible ÷ jours restants, arrondi à l'unité inférieure par prudence. L'argent prêté n'est compté qu'une fois rendu.",
        'Available = balance − upcoming bills − debt payments − reserved money. Per day = available ÷ days left, rounded down to stay prudent. Money you lent only counts once paid back.',
      );
  // Catégories
  String get addCategory => _t('Ajouter une catégorie', 'Add a category');
  String get newCategoryTitle => _t('Nouvelle catégorie', 'New category');
  String get renameCategoryTitle => _t('Renommer la catégorie', 'Rename the category');
  String get categoryNameLabel => _t('Nom de la catégorie', 'Category name');
  String get categoryNameRequired => _t('Donnez un nom à la catégorie.', 'Give the category a name.');
  String get commonBadge => _t('Commune', 'Common');
  String get inactiveBadge => _t('Désactivée', 'Disabled');
  String get rename => _t('Renommer', 'Rename');
  String get deactivate => _t('Désactiver', 'Disable');
  String get reactivate => _t('Réactiver', 'Enable');
  String get commonCategoryNote => _t(
        'Catégorie commune : gérée par beWise, vous ne pouvez pas la modifier.',
        'Common category: managed by beWise, you cannot change it.',
      );
  String categoryActionError(ApiException e) {
    if (e.isNetwork) return errNetwork;
    if (e.statusCode == 409) return _t('Une catégorie porte déjà ce nom.', 'A category already has this name.');
    return actionError(e);
  }

  // ---------------------------------------------------------------- Charges récurrentes (étape 5)
  String get addCharge => _t('Ajouter une charge', 'Add a bill');
  String get chargesError => _t('Impossible de charger vos charges.', "Couldn't load your bills.");
  String get chargesEmptyTitle => _t('Aucune charge enregistrée', 'No bills yet');
  String get chargesEmptyBody => _t(
        'Ajoutez votre loyer, vos abonnements ou vos factures régulières : ils seront retranchés de votre budget du jour.',
        'Add your rent, subscriptions or regular bills: they will be deducted from your daily budget.',
      );
  String get chargesPausedTitle => _t('Suspendues', 'Paused');
  String dueOverdue(int days) => _en
      ? (days == 1 ? 'Overdue by 1 day' : 'Overdue by $days days')
      : (days == 1 ? "En retard d'un jour" : 'En retard de $days jours');
  String get dueToday => _t("À payer aujourd'hui", 'Due today');
  String dueInDays(int days) => _en
      ? (days == 1 ? 'Tomorrow' : 'In $days days')
      : (days == 1 ? 'Demain' : 'Dans $days jours');
  String get chargePaused => _t('Suspendue', 'Paused');

  String frequencyLabel(String code) {
    switch (code) {
      case 'ONCE':
        return _t('Une seule fois', 'One time');
      case 'WEEKLY':
        return _t('Chaque semaine', 'Every week');
      case 'QUARTERLY':
        return _t('Chaque trimestre', 'Every quarter');
      case 'YEARLY':
        return _t('Chaque année', 'Every year');
      default:
        return _t('Chaque mois', 'Every month');
    }
  }

  String get markPaid => _t('Marquer comme payée', 'Mark as paid');
  String get skipOccurrence => _t('Passer cette échéance', 'Skip this due date');
  String get skipConfirmTitle => _t('Passer cette échéance ?', 'Skip this due date?');
  String get skipConfirmBody => _t(
        'Aucune dépense ne sera enregistrée. La charge passera à son échéance suivante.',
        'No expense will be recorded. The bill will move to its next due date.',
      );
  String get skipAction => _t('Passer', 'Skip');
  String get edit => _t('Modifier', 'Edit');
  String get pauseCharge => _t('Suspendre', 'Pause');
  String get resumeCharge => _t('Reprendre', 'Resume');
  String get deleteChargeTitle => _t('Supprimer cette charge ?', 'Delete this bill?');
  String get deleteChargeBody => _t(
        'Les dépenses déjà payées restent dans votre historique.',
        'Expenses already paid stay in your history.',
      );
  String get chargePaid => _t('Paiement enregistré', 'Payment recorded');
  String get chargeSkipped => _t('Échéance passée', 'Due date skipped');
  String get chargeSaved => _t('Charge enregistrée', 'Bill saved');
  String get chargeDeleted => _t('Charge supprimée', 'Bill deleted');
  String payChargeTitle(String name) => _t('Payer « $name »', 'Pay “$name”');
  String get payChargeHint => _t(
        'Une dépense sera ajoutée à votre historique et la prochaine échéance sera programmée.',
        'An expense will be added to your history and the next due date will be scheduled.',
      );
  String get payAction => _t('Payer', 'Pay');
  String get paymentDateLabel => _t('Date du paiement', 'Payment date');
  String get newChargeTitle => _t('Nouvelle charge', 'New bill');
  String get editChargeTitle => _t('Modifier la charge', 'Edit bill');
  String get chargeNameLabel => _t('Nom de la charge', 'Bill name');
  String get chargeNameHint => _t('Loyer, Internet, scolarité…', 'Rent, internet, school fees…');
  String get chargeNameRequired => _t('Donnez un nom à la charge.', 'Give the bill a name.');
  String get frequencyTitle => _t('Fréquence', 'Frequency');
  String get nextDueLabel => _t('Prochaine échéance', 'Next due date');

  String chargeError(ApiException e) {
    if (e.isNetwork) return errNetwork;
    switch (e.statusCode) {
      case 404:
        return _t("Cette charge n'existe plus.", 'This bill no longer exists.');
      case 409:
        return _t(
          'Cette échéance a déjà été traitée. Actualisez la liste.',
          'This due date has already been handled. Refresh the list.',
        );
      case 422:
        return errInvalidData;
      default:
        return errGeneric;
    }
  }

  // Budget : charges déduites
  String get budgetNoteReserved => _t(
        'Estimation indicative : les sommes à mettre de côté pour vos objectifs ne sont pas encore prises en compte.',
        'Indicative estimate: money set aside for your goals is not taken into account yet.',
      );
  String budgetChargesLine(String amount, String date) =>
      _t("Charges déduites : $amount (jusqu'au $date)", 'Bills deducted: $amount (until $date)');
  String budgetUntil(String date) => _t("jusqu'au $date", 'until $date');
  String get manageCharges => _t('Gérer mes charges récurrentes', 'Manage recurring bills');

  // ---------------------------------------------------------------- Objectifs d'épargne (étape 5B)
  String get newGoal => _t('Nouvel objectif', 'New goal');
  String get editGoalTitle => _t("Modifier l'objectif", 'Edit goal');
  String get goalsEmptyTitle => _t("Aucun objectif pour l'instant", 'No goals yet');
  String get goalsEmptyBody => _t(
        "Fixez un objectif (ordinateur, scolarité, voyage…), mettez de l'argent de côté et suivez votre progression.",
        'Set a goal (laptop, school fees, trip…), set money aside and follow your progress.',
      );
  String get goalsError => _t("Impossible de charger vos objectifs.", "Couldn't load your goals.");
  String get goalsArchivedTitle => _t('Archivés', 'Archived');
  String get goalReached => _t('Objectif atteint', 'Goal reached');
  String get goalOverdue => _t('Échéance dépassée', 'Past its due date');
  String get goalArchivedBadge => _t('Archivé', 'Archived');
  String get goalNoDeadline => _t('Sans échéance', 'No deadline');
  String goalSavedOf(String saved, String target) => _t('$saved sur $target', '$saved of $target');
  String goalSavedNow(String amount) => _t('Actuellement mis de côté : $amount', 'Currently set aside: $amount');
  String goalOf(String target) => _t('sur $target', 'of $target');
  String goalDueOn(String date) => _t('Échéance : $date', 'Due: $date');
  String goalEffort(String weekly, String monthly) => _t(
        'Effort indicatif : $weekly par semaine ou $monthly par mois',
        'Suggested effort: $weekly per week or $monthly per month',
      );
  String goalRemaining(String amount) => _t('Reste à mettre de côté : $amount', 'Left to set aside: $amount');
  String get goalNameLabel => _t("Nom de l'objectif", 'Goal name');
  String get goalNameHint => _t('Ordinateur, scolarité, voyage…', 'Laptop, school fees, trip…');
  String get goalNameRequired => _t("Donnez un nom à l'objectif.", 'Give the goal a name.');
  String get goalTargetLabel => _t('Montant à atteindre', 'Target amount');
  String get goalDeadlineLabel => _t('Échéance (facultatif)', 'Deadline (optional)');
  String get priorityTitle => _t('Priorité', 'Priority');
  String priorityLabel(String code) {
    switch (code) {
      case 'LOW':
        return _t('Basse', 'Low');
      case 'HIGH':
        return _t('Haute', 'High');
      default:
        return _t('Moyenne', 'Medium');
    }
  }

  String get goalSaved => _t('Objectif enregistré', 'Goal saved');
  String get goalDeleted => _t('Objectif supprimé', 'Goal deleted');
  String get goalSetAsideDone => _t('Somme mise de côté', 'Money set aside');
  String get goalWithdrawDone => _t('Somme retirée', 'Money withdrawn');
  String get setAside => _t('Mettre de côté', 'Set aside');
  String get withdrawAction => _t('Retirer', 'Withdraw');
  String setAsideTitle(String name) => _t('Mettre de côté pour « $name »', 'Set aside for “$name”');
  String withdrawTitle(String name) => _t('Retirer de « $name »', 'Withdraw from “$name”');
  String get contributionNoteLabel => _t('Note (facultatif)', 'Note (optional)');
  String get goalHistoryTitle => _t('Historique', 'History');
  String get noContributions => _t("Aucune somme mise de côté pour l'instant.", 'Nothing set aside yet.');
  String get contributionAddedLabel => _t('Mise de côté', 'Set aside');
  String get contributionWithdrawLabel => _t('Retrait', 'Withdrawal');
  String get goalVirtualNote => _t(
        'Cet argent reste sur votre solde : il est seulement mis de côté et retranché de votre budget du jour.',
        'This money stays in your balance: it is only set aside and deducted from your daily budget.',
      );
  String get archiveGoal => _t("Archiver l'objectif", 'Archive goal');
  String get unarchiveGoal => _t("Réactiver l'objectif", 'Reactivate goal');
  String get archiveConfirmTitle => _t('Archiver cet objectif ?', 'Archive this goal?');
  String get archiveConfirmBody => _t(
        "L'argent mis de côté sera libéré dans votre budget du jour. Si vous l'avez dépensé pour l'achat, enregistrez la dépense dans Transactions : elle réduira votre solde.",
        'The money set aside will be released into your daily budget. If you spent it on the purchase, record the expense in Transactions: it will reduce your balance.',
      );
  String get deleteGoalTitle => _t('Supprimer cet objectif ?', 'Delete this goal?');
  String get deleteGoalBody => _t(
        'Les sommes mises de côté seront libérées dans votre budget du jour.',
        'The money set aside will be released into your daily budget.',
      );
  String get withdrawTooMuch => _t(
        "Vous ne pouvez pas retirer plus que la somme mise de côté.",
        'You cannot withdraw more than what is set aside.',
      );

  String goalError(ApiException e) {
    if (e.isNetwork) return errNetwork;
    switch (e.statusCode) {
      case 404:
        return _t("Cet objectif n'existe plus.", 'This goal no longer exists.');
      case 409:
        return _t(
          "Cet objectif est archivé : réactivez-le pour mettre de l'argent de côté.",
          'This goal is archived: reactivate it to set money aside.',
        );
      case 422:
        return _t(
          'Montant impossible : il dépasse votre solde disponible, ou la somme mise de côté pour un retrait.',
          'Amount not possible: it exceeds your available balance, or the amount set aside for a withdrawal.',
        );
      default:
        return errGeneric;
    }
  }

  String budgetReservedLine(String amount) =>
      _t('Mis de côté pour vos objectifs : $amount', 'Set aside for your goals: $amount');
  String get manageGoals => _t('Gérer mes objectifs', 'Manage my goals');

  // ---------------------------------------------------------------- Alertes (étape 5C)
  String get alerts => _t('Alertes', 'Alerts');
  String get alertsEmptyTitle => _t('Aucune alerte', 'No alerts');
  String get alertsEmptyBody => _t(
        "Tout est en ordre : votre budget, vos charges et vos objectifs n'appellent aucune action.",
        'All good: your budget, bills and goals need no action right now.',
      );
  String get alertsError => _t("Impossible de charger vos alertes.", "Couldn't load your alerts.");
  String get alertsNote => _t(
        "Ces alertes sont calculées à partir de vos données : elles disparaissent d'elles-mêmes quand la situation change.",
        'These alerts are worked out from your data: they go away on their own when things change.',
      );
  String get whyAlert => _t('Pourquoi cette alerte ?', 'Why this alert?');
  String get dismissAlert => _t('Ignorer', 'Dismiss');
  String get seeDetails => _t('Voir', 'View');
  String get viewAlerts => _t('Voir mes alertes', 'View my alerts');

  String alertTitle(String type) {
    switch (type) {
      case 'BUDGET_EXHAUSTED':
        return _t('Budget épuisé', 'Budget used up');
      case 'BUDGET_LOW':
        return _t('Budget serré', 'Tight budget');
      case 'CHARGE_OVERDUE':
        return _t('Charge en retard', 'Overdue bill');
      case 'CHARGE_DUE_SOON':
        return _t('Charge à payer bientôt', 'Bill due soon');
      case 'GOAL_OVERDUE':
        return _t('Échéance dépassée', 'Goal past its due date');
      case 'GOAL_AT_RISK':
        return _t('Objectif à risque', 'Goal at risk');
      case 'DEBT_OVERDUE':
        return _t('Remboursement en retard', 'Overdue repayment');
      case 'DEBT_DUE_SOON':
        return _t('Remboursement à venir', 'Repayment due soon');
      case 'RECEIVABLE_OVERDUE':
        return _t('On tarde à vous rembourser', 'Late repayment to you');
      case 'RECEIVABLE_DUE_SOON':
        return _t('Remboursement attendu bientôt', 'Repayment expected soon');
      default:
        return _t('Alerte', 'Alert');
    }
  }

  String alertBudgetExhausted(String available) => _t(
        "Il vous reste $available à dépenser avant votre prochain revenu, une fois vos charges et vos sommes mises de côté retirées. Évitez toute dépense qui n'est pas essentielle.",
        'You have $available left to spend before your next income, after your bills and money set aside. Avoid any non-essential spending.',
      );
  String alertBudgetLow(String perDay, String average) => _t(
        'Votre budget du jour est de $perDay, soit moins de la moitié de ce que vous dépensez en moyenne ($average par jour).',
        'Your daily budget is $perDay, less than half of what you spend on average ($average a day).',
      );
  String alertChargeOverdue(String name, String amount, int days) => _en
      ? '“$name” ($amount) was due ${days == 1 ? '1 day' : '$days days'} ago.'
      : '« $name » ($amount) devait être payée il y a ${days == 1 ? '1 jour' : '$days jours'}.';
  String alertChargeDueSoon(String name, String amount, int days) => _en
      ? (days == 0
          ? '“$name” ($amount) is due today.'
          : '“$name” ($amount) is due in ${days == 1 ? '1 day' : '$days days'}.')
      : (days == 0
          ? '« $name » ($amount) est à payer aujourd\'hui.'
          : '« $name » ($amount) est à payer dans ${days == 1 ? '1 jour' : '$days jours'}.');
  String alertGoalOverdue(String name, String remaining) => _t(
        "L'objectif « $name » n'est pas atteint : il reste $remaining à mettre de côté.",
        'The goal “$name” was not reached: $remaining is still to be set aside.',
      );
  String alertGoalAtRisk(String name, int days, String progress) => _en
      ? 'Only ${days == 1 ? '1 day' : '$days days'} left for “$name”, and just $progress of the target is reached.'
      : 'Plus que ${days == 1 ? '1 jour' : '$days jours'} pour « $name », et seulement $progress de la cible est atteinte.';

  /// Intitulé d'un « facteur » : un chiffre qui a déclenché l'alerte.
  String factorLabel(String code, {String? alertType}) {
    if (code == 'remaining' && (alertType ?? '').startsWith('DEBT_')) return debtRemainingLabel;
    if (code == 'remaining' && (alertType ?? '').startsWith('RECEIVABLE_')) return lentRemainingLabel;
    switch (code) {
      case 'balance':
        return _t('Solde', 'Balance');
      case 'charges_due':
        return _t('Charges à venir', 'Upcoming bills');
      case 'debts_due':
        return _t('Échéances de dettes', 'Debt payments');
      case 'overdue_amount':
        return _t('Montant en retard', 'Overdue amount');
      case 'reserved':
        return _t('Mis de côté', 'Set aside');
      case 'available':
        return _t('Disponible', 'Available');
      case 'days_left':
        return _t('Jours restants', 'Days left');
      case 'per_day':
        return _t('Budget du jour', 'Daily budget');
      case 'average_daily_expense':
        return _t('Dépense moyenne par jour', 'Average spending per day');
      case 'amount':
        return _t('Montant', 'Amount');
      case 'due_date':
        return _t('Échéance', 'Due date');
      case 'days_overdue':
        return _t('Jours de retard', 'Days overdue');
      case 'days_until':
        return _t("Jours avant l'échéance", 'Days until due');
      case 'target':
        return _t('Montant visé', 'Target');
      case 'saved':
        return _t('Déjà épargné', 'Saved so far');
      case 'remaining':
        return _t('Reste à épargner', 'Left to save');
      case 'deadline':
        return _t("Date limite", 'Deadline');
      case 'progress':
        return _t('Progression', 'Progress');
      default:
        return code;
    }
  }

  // ---------------------------------------------------------------- Dettes et créances (étape 6B)
  String _daysText(int days) => _en ? (days == 1 ? '1 day' : '$days days') : (days == 1 ? '1 jour' : '$days jours');

  String get debtsTitle => _t('Dettes et créances', 'Debts and loans');
  String get debtsTabOwed => _t('À rembourser', 'To repay');
  String get debtsTabLent => _t('À recevoir', 'To collect');
  String get debtsError => _t('Impossible de charger vos dettes.', "Couldn't load your debts.");
  String get debtsOwedEmptyTitle => _t('Aucune dette enregistrée', 'No debts recorded');
  String get debtsOwedEmptyBody => _t(
        'Ajoutez un emprunt (proche, banque, microfinance…) : ses échéances seront retranchées de votre budget du jour et vous serez prévenu avant chaque date.',
        'Add a loan (family, bank, microfinance…): its payments will be deducted from your daily budget and you will be reminded before each date.',
      );
  String get debtsLentEmptyTitle => _t('Aucun prêt enregistré', 'No money lent');
  String get debtsLentEmptyBody => _t(
        "Notez l'argent que vous avez prêté pour savoir qui doit vous rembourser, et quand. Il n'est jamais compté comme de l'argent disponible.",
        'Write down the money you lent to know who has to pay you back, and when. It is never counted as available money.',
      );
  String get debtsSettledTitle => _t('Soldées', 'Settled');
  String get newDebt => _t('Nouvelle dette', 'New debt');
  String get newLoan => _t('Nouveau prêt', 'New loan');
  String get editDebtTitle => _t('Modifier la dette', 'Edit debt');
  String get editLoanTitle => _t('Modifier le prêt', 'Edit loan');
  String debtsOwedTotal(String amount) => _t('Reste à rembourser : $amount', 'Left to repay: $amount');
  String debtsLentTotal(String amount) => _t('Reste à recevoir : $amount', 'Left to collect: $amount');
  String debtsOverdueLine(String amount) => _t('Dont en retard : $amount', 'Of which overdue: $amount');

  String debtStatusLabel(String code) {
    switch (code) {
      case 'OVERDUE':
        return _t('En retard', 'Overdue');
      case 'SETTLED':
        return _t('Soldée', 'Settled');
      default:
        return _t('En cours', 'Ongoing');
    }
  }

  String counterpartyTypeLabel(String code) {
    switch (code) {
      case 'INDIVIDUAL':
        return _t('Particulier', 'Individual');
      case 'BANK':
        return _t('Banque', 'Bank');
      case 'MICROFINANCE':
        return _t('Microfinance', 'Microfinance');
      default:
        return _t('Autre', 'Other');
    }
  }

  String repaymentModeLabel(String code) {
    switch (code) {
      case 'LUMP_SUM':
        return _t('En une fois', 'In one go');
      case 'INSTALLMENTS':
        return _t('Par échéances', 'In installments');
      default:
        return _t('Souple', 'Flexible');
    }
  }

  String repaymentModeHint(String code) {
    switch (code) {
      case 'LUMP_SUM':
        return _t('Tout est rendu à une date limite.', 'Everything is paid back by a deadline.');
      case 'INSTALLMENTS':
        return _t(
          'Des échéances régulières (générées) ou saisies une par une.',
          'Regular installments (generated) or entered one by one.',
        );
      default:
        return _t('Quand c\'est possible, avec ou sans date limite.', 'Whenever possible, with or without a deadline.');
    }
  }

  String debtRemainingOf(String remaining, String principal) =>
      _t('Reste $remaining sur $principal', '$remaining left of $principal');
  String debtNextDue(String amount, String date) =>
      _t('Prochaine échéance : $amount le $date', 'Next payment: $amount on $date');
  String get debtNoDeadline => _t('Sans date limite', 'No deadline');
  String get repaymentStrategies => _t('Stratégies de remboursement', 'Repayment strategies');

  // Détail
  String get debtRemainingLabel => _t('Reste à rembourser', 'Left to repay');
  String get lentRemainingLabel => _t('Reste à recevoir', 'Left to collect');
  String debtPrincipalOf(String amount) => _t('sur $amount empruntés', 'of $amount borrowed');
  String lentPrincipalOf(String amount) => _t('sur $amount prêtés', 'of $amount lent');
  String debtBorrowedOn(String date) => _t('Emprunté le $date', 'Borrowed on $date');
  String lentOn(String date) => _t('Prêté le $date', 'Lent on $date');
  String debtDueOn(String date) => _t('Date limite : $date', 'Deadline: $date');
  String debtRate(String rate) => _t('Taux : $rate par an (intérêts simples)', 'Rate: $rate a year (simple interest)');
  String debtInterestPaid(String amount) => _t('Intérêts payés : $amount', 'Interest paid: $amount');
  String lentInterestReceived(String amount) => _t('Intérêts reçus : $amount', 'Interest received: $amount');
  String debtExpectedInterest(String amount) =>
      _t('Intérêts prévus (estimation) : $amount', 'Expected interest (estimate): $amount');
  String debtOverdueBy(String amount, int days) =>
      _t('En retard : $amount depuis ${_daysText(days)}', 'Overdue: $amount for ${_daysText(days)}');
  String debtRepaidBefore(String amount) =>
      _t('Déjà remboursé avant le suivi : $amount', 'Repaid before tracking: $amount');
  String get debtNotInBalanceNote => _t(
        'Antérieur à votre solde de départ : ce montant y était déjà compris. Seuls les remboursements modifient votre solde.',
        'Older than your starting balance: this amount was already included in it. Only repayments change your balance.',
      );
  String get debtSeparationNote => _t(
        'Un remboursement n\'est pas une dépense : il réduit votre solde sans fausser vos dépenses par catégorie. Les intérêts sont suivis à part.',
        'A repayment is not an expense: it reduces your balance without skewing your spending by category. Interest is tracked separately.',
      );
  String get lentSeparationNote => _t(
        "Un remboursement reçu n'est pas un revenu : il augmente votre solde sans fausser vos revenus. Cet argent n'est compté qu'une fois reçu.",
        'A repayment received is not income: it raises your balance without skewing your income. This money only counts once received.',
      );
  String get recordRepayment => _t('Enregistrer un remboursement', 'Record a repayment');
  String get recordRepaymentReceived => _t('Enregistrer un remboursement reçu', 'Record a repayment received');
  String get debtScheduleTitle => _t('Échéancier', 'Schedule');
  String installmentLabel(int seq) => _t('Échéance $seq', 'Installment $seq');
  String installmentStateLabel(String code) {
    switch (code) {
      case 'PAID':
        return _t('Payée', 'Paid');
      case 'PARTIAL':
        return _t('En partie payée', 'Partly paid');
      case 'LATE':
        return _t('En retard', 'Late');
      default:
        return _t('À venir', 'Upcoming');
    }
  }

  String installmentAlreadyPaid(String amount) => _t('Déjà versé : $amount', 'Already paid: $amount');
  String get debtHistoryTitle => _t('Historique des remboursements', 'Repayment history');
  String get noDebtPayments => _t("Aucun remboursement pour l'instant.", 'No repayments yet.');
  String paymentSplit(String capital, String interest) =>
      _t('Capital $capital · intérêts $interest', 'Principal $capital · interest $interest');
  String get cancelPayment => _t('Annuler ce remboursement', 'Cancel this repayment');
  String get cancelPaymentTitle => _t('Annuler ce remboursement ?', 'Cancel this repayment?');
  String get cancelPaymentBody => _t(
        'Le reste à payer et votre solde seront recalculés.',
        'What is left and your balance will be recalculated.',
      );
  String get cancelPaymentAction => _t('Annuler le remboursement', 'Cancel repayment');
  String get paymentCancelled => _t('Remboursement annulé', 'Repayment cancelled');
  String get similarChargesTitle => _t('Attention au double comptage', 'Watch out for double counting');
  String similarChargesBody(String names) => _t(
        'Vous avez aussi une charge récurrente « Remboursements » ($names). Si elle correspond à cette dette, supprimez-la : sinon la même mensualité serait retranchée deux fois de votre budget.',
        'You also have a recurring “Debt repayments” bill ($names). If it is the same loan, delete it: otherwise the same payment would be deducted twice from your budget.',
      );
  String get viewRecurringCharges => _t('Voir mes charges récurrentes', 'View recurring bills');
  String get deleteDebtTitle => _t('Supprimer cette dette ?', 'Delete this debt?');
  String get deleteLoanTitle => _t('Supprimer ce prêt ?', 'Delete this loan?');
  String get deleteDebtBody => _t(
        'Le montant et ses remboursements cesseront de compter dans votre solde, votre budget et vos alertes.',
        'The amount and its repayments will stop counting in your balance, budget and alerts.',
      );
  String get debtDeleted => _t('Dette supprimée', 'Debt deleted');
  String get loanDeleted => _t('Prêt supprimé', 'Loan deleted');
  String get debtSaved => _t('Dette enregistrée', 'Debt saved');
  String get loanSaved => _t('Prêt enregistré', 'Loan saved');
  String get repaymentRecorded => _t('Remboursement enregistré', 'Repayment recorded');

  String debtError(ApiException e) {
    if (e.isNetwork) return errNetwork;
    switch (e.statusCode) {
      case 404:
        return _t("Cette dette n'existe plus.", 'This debt no longer exists.');
      case 409:
        return _t('Elle est déjà soldée.', 'It is already settled.');
      case 422:
        return _t(
          "Informations impossibles : vérifiez les dates et les montants (le capital versé ne peut pas dépasser le reste, l'échéancier doit couvrir le capital).",
          'Not possible: check the dates and amounts (principal paid cannot exceed what is left, the schedule must cover the principal).',
        );
      default:
        return errGeneric;
    }
  }

  // Formulaire
  String get debtDirectionTitle => _t("De quoi s'agit-il ?", 'What is it?');
  String get directionOwedOption => _t('Je dois rembourser', 'I have to repay');
  String get directionLentOption => _t("On me doit (j'ai prêté)", 'I am owed (I lent money)');
  String get counterpartyOwedLabel => _t('À qui devez-vous cet argent ?', 'Who do you owe?');
  String get counterpartyLentLabel => _t('À qui avez-vous prêté ?', 'Who did you lend to?');
  String get counterpartyHint => _t('Nom, banque, microfinance…', 'Name, bank, microfinance…');
  String get counterpartyRequired => _t('Indiquez un nom.', 'Enter a name.');
  String get counterpartyTypeTitle => _t('Type', 'Type');
  String get principalOwedLabel => _t('Montant emprunté', 'Amount borrowed');
  String get principalLentLabel => _t('Montant prêté', 'Amount lent');
  String get borrowedOnLabel => _t("Date de l'emprunt", 'Date borrowed');
  String get lentOnLabel => _t('Date du prêt', 'Date lent');
  String get rateLabel => _t("Taux d'intérêt annuel (facultatif)", 'Annual interest rate (optional)');
  String get rateHint => _t("Intérêts simples. Laissez vide s'il n'y en a pas.", 'Simple interest. Leave empty if none.');
  String get rateInvalid => _t('Taux invalide (0 à 300 %)', 'Invalid rate (0 to 300%)');
  String get repaymentModeTitle => _t('Remboursement', 'Repayment');
  String get dueDateLabel => _t('Date limite', 'Deadline');
  String get dueDateOptionalLabel => _t('Date limite (facultatif)', 'Deadline (optional)');
  String get dueDateRequired => _t('Choisissez une date limite.', 'Pick a deadline.');
  String get scheduleGenerate => _t('Échéances égales', 'Equal installments');
  String get scheduleManual => _t('Saisir les échéances', 'Enter installments');
  String get installmentCountLabel => _t("Nombre d'échéances", 'Number of installments');
  String get installmentCountInvalid => _t('Entre 1 et 360', 'Between 1 and 360');
  String get firstDueLabel => _t('Première échéance', 'First installment');
  String get installmentAmountLabel =>
      _t('Montant de chaque échéance (facultatif)', 'Amount of each installment (optional)');
  String get installmentAmountHint => _t(
        'Vide : capital et intérêts sont répartis en parts égales.',
        'Empty: principal and interest are split into equal parts.',
      );
  String get addInstallment => _t('Ajouter une échéance', 'Add an installment');
  String get removeInstallment => _t('Retirer cette échéance', 'Remove this installment');
  String get installmentsRequired => _t('Ajoutez au moins une échéance.', 'Add at least one installment.');
  String get ongoingTitle => _t("Déjà en partie remboursé avant aujourd'hui", 'Partly repaid before today');
  String get ongoingSubtitle => _t(
        "Indiquez le capital déjà remboursé : il ne modifie pas votre solde.",
        'Enter the principal already repaid: it does not change your balance.',
      );
  String get repaidBeforeLabel => _t('Capital déjà remboursé', 'Principal already repaid');
  String get repaidBeforeTooMuch =>
      _t('Il doit être inférieur au montant de départ.', 'It must be lower than the starting amount.');
  String get scheduleChangeNote => _t(
        'Les remboursements déjà faits seront répartis sur le nouvel échéancier, la plus ancienne échéance d\'abord.',
        'Repayments already made will be spread over the new schedule, oldest installment first.',
      );

  // Feuille de remboursement
  String repayTitle(String name) => _t('Rembourser « $name »', 'Repay “$name”');
  String repaymentFromTitle(String name) => _t('Remboursement de « $name »', 'Repayment from “$name”');
  String get capitalLabel => _t('Capital', 'Principal');
  String get interestLabel => _t('Intérêts (facultatif)', 'Interest (optional)');
  String get capitalTooMuch => _t('Plus que le reste à rembourser.', 'More than what is left.');
  String get paymentEmpty => _t('Indiquez un capital ou des intérêts.', 'Enter a principal or interest amount.');
  String get repaymentHintOwed => _t(
        'Aucune dépense ne sera créée : le solde baisse du total versé, le reste à rembourser du capital seulement.',
        'No expense will be created: your balance goes down by the total paid, what is left by the principal only.',
      );
  String get repaymentHintLent => _t(
        "Aucun revenu ne sera créé : le solde augmente du total reçu, le reste à recevoir du capital seulement.",
        'No income will be created: your balance goes up by the total received, what is left by the principal only.',
      );
  String remainingNow(String amount) => _t('Reste actuellement : $amount', 'Currently left: $amount');

  // Stratégies
  String get strategyIntro => _t(
        'Deux façons classiques de rembourser plusieurs dettes. Indiquez ce que vous pouvez y consacrer chaque mois pour les comparer.',
        'Two classic ways to repay several debts. Enter what you can put towards them each month to compare.',
      );
  String get monthlyBudgetLabel => _t('Budget mensuel pour vos dettes', 'Monthly budget for your debts');
  String get compareAction => _t('Comparer', 'Compare');
  String minimumMonthlyLine(String amount) =>
      _t('Minimum demandé par vos échéanciers : $amount par mois', 'Minimum required by your schedules: $amount a month');
  String strategyName(String code) => code == 'SNOWBALL' ? _t('Boule de neige', 'Snowball') : 'Avalanche';
  String strategyExplain(String code) => code == 'SNOWBALL'
      ? _t('La plus petite dette d\'abord : des victoires rapides, qui motivent.', 'Smallest debt first: quick wins that keep you going.')
      : _t('Le taux le plus élevé d\'abord : vous payez le moins d\'intérêts.', 'Highest rate first: you pay the least interest.');
  String strategyMonths(int months) => _en
      ? (months == 1 ? 'All repaid in 1 month' : 'All repaid in $months months')
      : (months == 1 ? 'Tout remboursé en 1 mois' : 'Tout remboursé en $months mois');
  String strategyInterest(String amount) => _t('Intérêts estimés : $amount', 'Estimated interest: $amount');
  String strategyPaidOff(int month) => _t('soldée au mois $month', 'paid off in month $month');
  String get strategyInfeasible => _t(
        'Ce budget ne suffit pas : il ne couvre pas les minimums de vos échéanciers, ou pas même les intérêts.',
        'This budget is not enough: it does not cover your schedule minimums, or not even the interest.',
      );
  String strategyCheapest(String name, String amount) =>
      _t('$name vous fait économiser $amount d\'intérêts.', '$name saves you $amount in interest.');
  String get strategySame => _t('Les deux stratégies coûtent autant d\'intérêts.', 'Both strategies cost the same interest.');
  String strategyRateLine(String rate) => _t('$rate par an', '$rate a year');
  String get strategyNoRate => _t('sans intérêt', 'no interest');
  String get strategyEmpty => _t('Aucune dette à rembourser : rien à comparer.', 'No debt to repay: nothing to compare.');
  String get strategyEstimateNote => _t(
        'Estimation : chaque mois, les intérêts simples s\'ajoutent, chaque dette reçoit son minimum, puis tout le reste va à la dette prioritaire.',
        'Estimate: each month simple interest is added, every debt gets its minimum, then everything else goes to the priority debt.',
      );
  String get strategyChosenBadge => _t('La moins chère', 'Cheapest');

  // Question de départ
  String get debtsQuestionTitle => _t('Avez-vous des emprunts en cours ?', 'Do you have any loans in progress?');
  String get debtsQuestionBody => _t(
        'Argent emprunté à un proche, à une banque, à une microfinance… Ses échéances seront retranchées de votre budget du jour et vous serez prévenu avant chaque date.',
        'Money borrowed from family, a bank, a microfinance institution… Its payments will be deducted from your daily budget and you will be reminded before each date.',
      );
  String get debtsQuestionYes => _t('Oui, ajouter un emprunt', 'Yes, add a loan');
  String get debtsQuestionNo => _t("Non, je n'ai pas d'emprunt", 'No, I have no loans');
  String get debtsQuestionLater => _t(
        'Vous pourrez en ajouter à tout moment dans Plus > Dettes et créances, ainsi que l\'argent que vous avez prêté.',
        'You can add some at any time in More > Debts and loans, as well as money you lent.',
      );

  // Accueil et budget
  String debtsCardOwed(String amount) => _t('À rembourser : $amount', 'To repay: $amount');
  String debtsCardLent(String amount) => _t('À recevoir : $amount', 'To collect: $amount');
  String debtsCardOverdue(String amount) => _t('dont $amount en retard', 'including $amount overdue');
  String get debtsCardLentNote => _t(
        "L'argent à recevoir n'est pas compté dans votre budget tant qu'il n'est pas rendu.",
        'Money to collect is not counted in your budget until it is paid back.',
      );
  String get budgetDebts => _t('Échéances de dettes', 'Debt payments');
  String budgetDebtsLine(String amount) => _t('Échéances de dettes déduites : $amount', 'Debt payments deducted: $amount');
  String get manageDebts => _t('Gérer mes dettes', 'Manage my debts');

  // Alertes
  String alertDebtOverdue(String name, String amount, int days) => _t(
        '« $name » : $amount auraient dû être remboursés il y a ${_daysText(days)}.',
        '“$name”: $amount should have been repaid ${_daysText(days)} ago.',
      );
  String alertDebtDueSoon(String name, String amount, int days) => days == 0
      ? _t('Remboursement de $amount à « $name » aujourd\'hui.', 'Repayment of $amount to “$name” due today.')
      : _t('Remboursement de $amount à « $name » dans ${_daysText(days)}.', 'Repayment of $amount to “$name” due in ${_daysText(days)}.');
  String alertReceivableOverdue(String name, String amount, int days) => _t(
        '« $name » devait vous rembourser $amount il y a ${_daysText(days)}. Pensez à le relancer.',
        '“$name” was due to pay you back $amount ${_daysText(days)} ago. Consider a reminder.',
      );
  String alertReceivableDueSoon(String name, String amount, int days) => days == 0
      ? _t('« $name » doit vous rembourser $amount aujourd\'hui.', '“$name” is due to pay you back $amount today.')
      : _t('« $name » doit vous rembourser $amount dans ${_daysText(days)}.', '“$name” is due to pay you back $amount in ${_daysText(days)}.');

  // ---------------------------------------------------------------- Simulateur (étape 7)
  String _monthsText(int months) =>
      _en ? (months == 1 ? '1 month' : '$months months') : '$months mois';

  String get simTabPurchase => _t("Et si j'achète ?", 'What if I buy?');
  String get simTabSavings => _t("Scénario d'économie", 'Savings scenario');
  String get simIntro => _t(
        "Testez un achat avant de le faire : beWise compare un achat immédiat et un achat différé, avec vos charges, vos dettes et vos objectifs. La décision vous appartient.",
        'Test a purchase before making it: beWise compares buying now and buying later, with your bills, debts and goals. The decision is yours.',
      );
  String get purchaseNameLabel => _t('Quel achat ?', 'What purchase?');
  String get purchaseNameHint => _t('Téléphone, moto, frais de scolarité…', 'Phone, motorbike, school fees…');
  String get purchaseNameRequired => _t("Donnez un nom à l'achat.", 'Give the purchase a name.');
  String get purchaseDateLabel => _t("Date de l'achat", 'Purchase date');
  String get deferredDateLabel => _t("Date de l'achat différé", 'Deferred purchase date');
  String get deferredDefault => _t('Après votre prochain revenu', 'After your next income');
  String get categoryOptionalLabel => _t('Catégorie (facultatif)', 'Category (optional)');
  String get essentialTitle => _t('Achat essentiel', 'Essential purchase');
  String get essentialSubtitle => _t(
        'Nourriture, santé, loyer, scolarité… Sans choix de votre part, beWise se fie à la catégorie.',
        'Food, health, rent, school… If you do not choose, beWise goes by the category.',
      );
  String get payOptionsTitle => _t("Façons de payer (jusqu'à 3)", 'Ways to pay (up to 3)');
  String payKindLabel(String code) {
    switch (code) {
      case 'INSTALLMENTS':
        return _t('En plusieurs fois', 'In installments');
      case 'GOAL':
        return _t('Avec un objectif', 'From a goal');
      default:
        return _t('Comptant', 'Cash');
    }
  }

  String get addPayOption => _t('Ajouter une façon de payer', 'Add a way to pay');
  String get removePayOption => _t('Retirer cette façon de payer', 'Remove this way to pay');
  String get goalChoiceLabel => _t('Objectif utilisé', 'Goal used');
  String get goalChoiceRequired => _t('Choisissez un objectif.', 'Choose a goal.');
  String get noActiveGoals => _t("Aucun objectif actif pour l'instant.", 'No active goal yet.');
  String get simulateAction => _t('Simuler', 'Simulate');
  String simError(ApiException e) {
    if (e.isNetwork) return errNetwork;
    if (e.statusCode == 422) {
      return _t(
        'Simulation impossible : vérifiez le montant, les dates et les façons de payer.',
        'Cannot simulate: check the amount, the dates and the ways to pay.',
      );
    }
    return errGeneric;
  }

  // Résultat
  String get simBaselineTitle => _t('Sans cet achat', 'Without this purchase');
  String simBaselineLine(String perDay, String date) =>
      _t("Vous pouvez dépenser $perDay par jour jusqu'au $date.", 'You can spend $perDay a day until $date.');
  String simProjectedLine(String amount, String date) =>
      _t('Solde prévu au $date : $amount', 'Expected balance on $date: $amount');
  String payOptionTitle(String code, int count, String? rate, String? goalName) {
    switch (code) {
      case 'INSTALLMENTS':
        final base = _t('En $count fois', 'In $count payments');
        return rate == null ? base : _t('$base à $rate', '$base at $rate');
      case 'GOAL':
        return _t('Avec « ${goalName ?? ''} »', 'From “${goalName ?? ''}”');
      default:
        return _t('Comptant', 'Cash');
    }
  }

  String simTotalCost(String amount) => _t('Coût total : $amount', 'Total cost: $amount');
  String simInterest(String amount) => _t('dont intérêts : $amount', 'including interest: $amount');
  String simInstallment(String amount, String frequency) => frequency == 'WEEKLY'
      ? _t('$amount par semaine', '$amount a week')
      : _t('$amount par mois', '$amount a month');
  String simGoalUsed(String amount, String progress) =>
      _t("Pris sur l'objectif : $amount (il restera à $progress)", 'Taken from the goal: $amount (it will be at $progress)');
  String get simNow => _t('Maintenant', 'Now');
  String simOn(String date) => _t('Le $date', 'On $date');

  String assessmentLabel(String code) {
    switch (code) {
      case 'COMFORTABLE':
        return _t('Confortable', 'Comfortable');
      case 'TIGHT':
        return _t('Serré', 'Tight');
      case 'DIFFICULT':
        return _t('Difficile', 'Difficult');
      case 'TO_PLAN':
        return _t('À prévoir', 'To plan');
      default:
        return _t('Impossible', 'Not possible');
    }
  }

  String assessmentExplain(String code) {
    switch (code) {
      case 'COMFORTABLE':
        return _t('Votre budget du jour reste confortable.', 'Your daily budget stays comfortable.');
      case 'TIGHT':
        return _t('Possible, mais votre budget devient serré.', 'Possible, but your budget gets tight.');
      case 'DIFFICULT':
        return _t(
          'Des charges ou des échéances ne seraient plus couvertes.',
          'Some bills or debt payments would no longer be covered.',
        );
      case 'TO_PLAN':
        return _t(
          "Achat essentiel : organisez-le pour qu'il ne mette pas vos charges en danger.",
          'Essential purchase: plan it so it does not put your bills at risk.',
        );
      default:
        return _t("Vous n'avez pas cet argent pour l'instant.", "You don't have this money yet.");
    }
  }

  String simPerDayAfter(String amount) => _t('Il resterait $amount par jour', '$amount a day would be left');
  String simAvailableAfter(String amount) => _t('Disponible après : $amount', 'Available after: $amount');
  String simPrepare(String amount, String date) =>
      _t('Pour être prêt le $date, mettez $amount de côté par jour', 'To be ready on $date, set aside $amount a day');
  String simPerDayIfPreparing(String amount) =>
      _t('(il vous resterait $amount par jour)', '($amount a day would be left)');
  String simGoalBroken(String name, String amount) => _t(
        "L'objectif « $name » ne tiendrait plus ($amount à mettre de côté d'ici votre prochain revenu).",
        'The goal “$name” would no longer be on track ($amount to set aside before your next income).',
      );
  String get simWhy => _t('Pourquoi ?', 'Why?');

  String simFactorLabel(String code) {
    switch (code) {
      case 'available_before':
        return _t('Disponible avant', 'Available before');
      case 'paid_before_horizon':
        return _t('Payé avant le prochain revenu', 'Paid before your next income');
      case 'available_after':
        return _t('Disponible après', 'Available after');
      case 'per_day_after':
        return _t('Par jour après', 'Per day after');
      case 'goal_used':
        return _t("Pris sur l'objectif", 'Taken from the goal');
      case 'paid_after_horizon':
        return _t('Payé après le prochain revenu', 'Paid after your next income');
      case 'prepare_per_day':
        return _t('À mettre de côté par jour', 'To set aside per day');
      default:
        return factorLabel(code);
    }
  }

  String get simSuggestionsTitle => _t('Pistes à envisager', 'Options to consider');
  String suggestionDefer(String date) =>
      _t('Attendre le $date : votre budget actuel ne serait pas touché.', 'Wait until $date: your current budget would not be affected.');
  String suggestionSpread(int count, String amount) => _t(
        'Payer en $count fois ($amount par mois), si le vendeur l\'accepte.',
        'Pay in $count installments ($amount a month), if the seller agrees.',
      );
  String suggestionUseGoal(String name, String amount) =>
      _t('Utiliser l\'argent mis de côté pour « $name » ($amount).', 'Use the money set aside for “$name” ($amount).');
  String suggestionCreateGoal(String weekly, String monthly, String date) => _t(
        'Créer un objectif : $weekly par semaine ou $monthly par mois pour l\'avoir le $date.',
        'Create a goal: $weekly a week or $monthly a month to have it by $date.',
      );
  String get simHypothesesTitle => _t('Hypothèses du calcul', 'Assumptions');

  String hypothesisText(String code, String value) {
    switch (code) {
      case 'BALANCE_FROM_RECORDS':
        return _t('Solde calculé à partir de vos opérations : $value.', 'Balance worked out from your records: $value.');
      case 'HORIZON_NEXT_INCOME':
        return _t("Période : jusqu'à votre prochain revenu, le $value.", 'Period: until your next income, on $value.');
      case 'HORIZON_30_DAYS':
        return _t(
          "Date du prochain revenu inconnue : calcul sur 30 jours (jusqu'au $value).",
          'Next income date unknown: worked out over 30 days (until $value).',
        );
      case 'COMMITMENTS_INCLUDED':
        return _t(
          "Charges et échéances de dettes à payer d'ici là : $value.",
          'Bills and debt payments due by then: $value.',
        );
      case 'AVERAGE_DAILY_EXPENSE':
        return _t(
          'Vous dépensez en moyenne $value par jour (30 derniers jours).',
          'You spend $value a day on average (last 30 days).',
        );
      case 'RESERVED_KEPT':
        return _t(
          "L'argent mis de côté pour vos objectifs ($value) reste réservé.",
          'Money set aside for your goals ($value) stays reserved.',
        );
      case 'EXPECTED_INCOME_NOT_COUNTED':
        return _t('Revenus attendus non comptés : $value.', 'Expected income not counted: $value.');
      case 'SIMPLE_INTEREST':
        return _t('Intérêts simples, estimés.', 'Simple interest, estimated.');
      case 'NEXT_INCOME_UNKNOWN':
        return _t(
          "Le montant de votre prochain revenu n'est pas connu : ce qui se paie après n'est pas retiré de votre budget actuel.",
          'The amount of your next income is unknown: what is paid after it is not taken from your current budget.',
        );
      case 'SPREAD_NEEDS_SELLER':
        return _t('Payer en plusieurs fois suppose que le vendeur l\'accepte.', 'Paying in installments assumes the seller agrees.');
      case 'AVERAGE_WINDOW_DAYS':
        return _t('Moyenne calculée sur $value jours.', 'Average worked out over $value days.');
      case 'ESTIMATE_NOT_GUARANTEED':
        return _t("C'est une estimation, pas un résultat garanti.", 'This is an estimate, not a guaranteed result.');
      case 'SAVING_SET_ASIDE':
        return _t(
          "Les durées supposent que l'économie est mise de côté chaque mois.",
          'The durations assume the saving is set aside every month.',
        );
      case 'HISTORY_TOO_SHORT':
        return _t("Il faut au moins $value jours d'historique.", 'At least $value days of history are needed.');
      default:
        return value.isEmpty ? code : '$code : $value';
    }
  }

  String get simDecisionNote =>
      _t('Ce sont des estimations : la décision vous appartient.', 'These are estimates: the decision is yours.');
  String get simRecordExpense => _t('Enregistrer la dépense', 'Record the expense');
  String get simCreateGoal => _t('Créer un objectif', 'Create a goal');
  String get simRecordDebt => _t('Enregistrer comme dette', 'Record as a debt');
  String get essentialBadge => _t('Essentiel', 'Essential');
  String get optionalBadge => _t('Facultatif', 'Optional');

  // Scénario d'économie
  String get savingsIntro => _t(
        "Estimez ce que rapporterait une petite réduction d'une catégorie de dépenses. C'est une piste, pas une obligation.",
        'Estimate what a small cut in one spending category would bring. It is an idea, not an obligation.',
      );
  String get savingsCategoryLabel => _t('Catégorie de dépenses', 'Spending category');
  String reductionLabel(int pct) => _t('Réduction : $pct %', 'Reduction: $pct%');
  String get savingsPurchaseLabel => _t("Montant d'un achat à financer (facultatif)", 'Amount of a purchase to fund (optional)');
  String get estimateAction => _t('Estimer', 'Estimate');
  String savingsMonthlyAverage(String amount, int days) => _t(
        'Vous dépensez en moyenne $amount par mois dans cette catégorie (calcul sur $days jours).',
        'You spend $amount a month on average in this category (worked out over $days days).',
      );
  String savingsMonthlySaving(int pct, String amount) =>
      _t('Avec −$pct % : environ $amount d\'économie par mois.', 'With −$pct%: about $amount saved a month.');
  String savingsGoalMonths(String name, int months) =>
      _t('« $name » atteint en ${_monthsText(months)}', '“$name” reached in ${_monthsText(months)}');
  String savingsPurchaseMonths(String amount, int months) =>
      _t('Achat de $amount financé en ${_monthsText(months)}', 'Purchase of $amount funded in ${_monthsText(months)}');
  String get savingsEssentialNote => _t(
        "Catégorie essentielle : réduire peut être difficile. Ne vous privez pas de l'essentiel.",
        'Essential category: cutting back may be hard. Do not go without what you need.',
      );
  String savingsHistoryShort(int days) => _t(
        "Pas encore assez d'historique ($days jours) : beWise a besoin d'au moins un mois de dépenses pour estimer.",
        'Not enough history yet ($days days): beWise needs at least a month of spending to estimate.',
      );
  String get savingsNoSaving => _t(
        "Aucune dépense dans cette catégorie sur la période : rien à économiser ici.",
        'No spending in this category over the period: nothing to save here.',
      );

  // ---------------------------------------------------------------- Prévisions (étape 8)
  String get forecastsTitle => _t('Prévisions', 'Forecasts');
  String get forecastIntro => _t(
        'Estimations tirées de vos habitudes : elles sont distinctes de vos opérations réelles et ne remplacent pas vos décisions.',
        'Estimates drawn from your habits: they are separate from your real records and do not replace your decisions.',
      );
  String get forecastError => _t('Impossible de charger les prévisions.', "Couldn't load the forecasts.");
  String forecastHistoryShort(int days) => _t(
        "Pas encore assez d'historique ($days jours) : beWise a besoin d'au moins un mois de dépenses pour faire des prévisions. En attendant, votre budget du jour reste disponible.",
        'Not enough history yet ($days days): beWise needs at least a month of spending to forecast. Meanwhile, your daily budget is still available.',
      );
  String uncertaintyLabel(String code) {
    switch (code) {
      case 'LOW':
        return _t('Incertitude faible', 'Low uncertainty');
      case 'MEDIUM':
        return _t('Incertitude moyenne', 'Medium uncertainty');
      default:
        return _t('Incertitude forte', 'High uncertainty');
    }
  }

  String uncertaintyExplain(String code, int days) {
    switch (code) {
      case 'LOW':
        return _t('Calculé sur $days jours ; vos dépenses varient peu d\'une semaine à l\'autre.',
            'Based on $days days; your spending varies little from week to week.');
      case 'MEDIUM':
        return _t('Calculé sur $days jours ; vos dépenses varient assez d\'une semaine à l\'autre.',
            'Based on $days days; your spending varies quite a bit from week to week.');
      default:
        return _t('Calculé sur $days jours ; historique court ou dépenses très variables : prenez ces chiffres avec prudence.',
            'Based on $days days; short history or very variable spending: treat these figures with care.');
    }
  }

  String get forecastBalanceTitle => _t('Votre solde dans les 30 prochains jours', 'Your balance over the next 30 days');
  String get forecastLegendMid => _t('Estimation', 'Estimate');
  String get forecastLegendRange => _t('Fourchette', 'Range');
  String get forecastLegendExpected => _t('Si vos entrées attendues arrivent', 'If expected money comes in');
  String forecastLowest(String amount, String date) =>
      _t('Point le plus bas : $amount le $date', 'Lowest point: $amount on $date');
  String forecastRiskLikely(String date) => _t(
        'Votre solde risque de passer sous zéro vers le $date.',
        'Your balance is likely to go below zero around $date.',
      );
  String forecastRiskPossible(String date) => _t(
        'Si vos dépenses sont plus élevées que d\'habitude, votre solde pourrait passer sous zéro vers le $date.',
        'If you spend more than usual, your balance could go below zero around $date.',
      );
  String get forecastNoRisk => _t('Votre solde reste positif sur la période.', 'Your balance stays positive over the period.');
  String forecastNextIncomeUnknown(String date) => _t(
        "Votre prochain revenu (le $date) n'est pas compté, faute de montant : enregistrez-le comme revenu attendu pour le voir sur la courbe.",
        'Your next income (on $date) is not counted as its amount is unknown: record it as expected income to see it on the curve.',
      );
  String get forecastChartLabel => _t(
        'Graphique du solde prévu pour les 30 prochains jours, avec sa fourchette',
        'Chart of the expected balance over the next 30 days, with its range',
      );
  String get forecastWeekTitle => _t('Les 7 prochains jours', 'The next 7 days');
  String get forecastMonthTitle => _t('Ce mois-ci', 'This month');
  String forecastBetween(String low, String high) => _t('Entre $low et $high', 'Between $low and $high');
  String forecastAbout(String amount) => _t('environ $amount', 'about $amount');
  String forecastAlreadySpent(String amount) => _t('Déjà sorti : $amount', 'Already spent: $amount');
  String forecastScheduled(String amount) =>
      _t('Charges et échéances prévues : $amount', 'Scheduled bills and debt payments: $amount');
  String forecastVariable(String amount) =>
      _t('Dépenses courantes estimées : $amount', 'Estimated everyday spending: $amount');
  String forecastDailyAverage(String amount) => _t(
        'Vous dépensez en moyenne $amount par jour, hors charges récurrentes.',
        'You spend $amount a day on average, excluding recurring bills.',
      );
  String get forecastRisingTitle => _t('Catégories en hausse', 'Categories on the rise');
  String forecastRisingLine(String recent, String previous, String pct) => _t(
        '30 derniers jours : $recent (contre $previous par mois avant, $pct)',
        'Last 30 days: $recent (vs $previous a month before, $pct)',
      );
  String forecastRisingNew(String recent) =>
      _t('Nouvelle : $recent sur les 30 derniers jours', 'New: $recent over the last 30 days');
  String get forecastRisingNone =>
      _t('Aucune catégorie en forte hausse : vos habitudes sont stables.', 'No category is rising sharply: your habits are steady.');
  String get forecastSavingsTitle => _t("Capacité d'épargne probable", 'Likely saving capacity');
  String forecastSavingsLine(String mid, String low, String high) =>
      _t('Environ $mid par mois (entre $low et $high)', 'About $mid a month (between $low and $high)');
  String forecastSavingsDetail(String income, String expense, String debt) => _t(
        'Revenus reçus $income − dépenses $expense − remboursements $debt, en moyenne par mois',
        'Income received $income − spending $expense − repayments $debt, on average per month',
      );
  String get forecastSavingsNegative => _t(
        "Ces derniers mois, vos sorties ont dépassé vos revenus. Si vous souhaitez constituer une réserve, les dépenses non essentielles sont la piste la plus simple.",
        'Recently, money going out has exceeded your income. If you want to build a reserve, non-essential spending is the easiest place to start.',
      );
  String forecastCoversGoals(String effort) => _t(
        'Cela couvre l\'effort demandé par vos objectifs ($effort par mois).',
        'This covers the effort your goals ask for ($effort a month).',
      );
  String forecastShortOfGoals(String effort) => _t(
        'L\'effort demandé par vos objectifs ($effort par mois) dépasse cette capacité : vous pourriez repousser une échéance.',
        'The effort your goals ask for ($effort a month) exceeds this capacity: you could push back a deadline.',
      );
  String get forecastHypothesesTitle => _t('Hypothèses et limites', 'Assumptions and limits');
  String forecastHypothesis(String code, String value) {
    switch (code) {
      case 'WINDOW_DAYS':
        return _t('Calcul sur les $value derniers jours.', 'Worked out over the last $value days.');
      case 'UNCERTAINTY':
        return uncertaintyLabel(value);
      case 'VARIABLE_ESTIMATED':
        return _t('Dépenses courantes estimées à $value par jour.', 'Everyday spending estimated at $value a day.');
      case 'SCHEDULED_AT_DATE':
        return _t(
          'Charges récurrentes et échéances de dettes placées à leur date (une échéance en retard est comptée demain).',
          'Recurring bills and debt payments placed on their date (an overdue one is counted tomorrow).',
        );
      case 'NO_EXPECTED_INCOME_IN_MAIN_CURVE':
        return _t('La courbe principale ne compte aucun revenu attendu.', 'The main curve counts no expected income.');
      case 'DEBT_PAYMENTS_INCLUDED':
        return _t('Les remboursements de dettes comptent comme des sorties d\'argent.', 'Debt repayments count as money going out.');
      case 'EXPECTED_INFLOWS':
        return _t(
          'Entrées attendues sur la période : $value (revenus attendus, argent qu\'on vous doit).',
          'Expected money in over the period: $value (expected income, money owed to you).',
        );
      case 'NEXT_INCOME_AMOUNT_UNKNOWN':
        return _t('Prochain revenu le $value, montant inconnu : non compté.', 'Next income on $value, amount unknown: not counted.');
      case 'SAVINGS_ONE_MONTH':
        return _t(
          "Capacité d'épargne mesurée sur un seul mois : la fourchette est large.",
          'Saving capacity measured over a single month: the range is wide.',
        );
      case 'HISTORY_TOO_SHORT':
        return _t("Il faut au moins $value jours d'historique.", 'At least $value days of history are needed.');
      default:
        return value.isEmpty ? code : '$code : $value';
    }
  }

  String get forecastHomeTitle => _t('Prévision (estimation)', 'Forecast (estimate)');
  String forecastHomeMonth(String low, String high) =>
      _t('Sorties du mois : entre $low et $high', 'Money out this month: between $low and $high');
  String get seeForecasts => _t('Voir les prévisions', 'See forecasts');

  // ---------------------------------------------------------------- Analyse des habitudes (étape 9)
  String get analysisTitle => _t('Mes habitudes', 'My habits');
  String get analysisIntro => _t(
        "Ce que disent vos dépenses récentes. Ce sont des constats pour vous aider à décider, pas des reproches.",
        'What your recent spending shows. These are observations to help you decide, not criticism.',
      );
  String get analysisError => _t("Impossible de charger l'analyse.", "Couldn't load the analysis.");
  String analysisHistoryShort(int days) => _t(
        "Pas encore assez d'historique ($days jours) : il faut au moins un mois de dépenses pour en tirer des constats.",
        'Not enough history yet ($days days): at least a month of spending is needed to draw conclusions.',
      );
  String analysisPeriod(int days, String total) =>
      _t('Sur les $days derniers jours : $total dépensés', 'Over the last $days days: $total spent');
  String get averagesTitle => _t('En moyenne', 'On average');
  String get perDayShort => _t('par jour', 'a day');
  String get perWeekShort => _t('par semaine', 'a week');
  String get perMonthShort => _t('par mois', 'a month');
  String get topCategoriesTitle => _t('Où va votre argent', 'Where your money goes');
  String perMonthAmount(String amount) => _t('$amount par mois', '$amount a month');
  String get evolutionTitle => _t('Évolution sur 3 mois', 'Last 3 months');
  String evolutionChange(String pct) =>
      _t('Dépenses du dernier mois : $pct par rapport au précédent', 'Spending last month: $pct vs the one before');
  String get recurringPatternsTitle => _t('Dépenses qui reviennent', 'Recurring spending');
  String get recurringPatternsBody => _t(
        "Elles reviennent régulièrement mais ne sont pas déclarées comme charges : les déclarer permet de les prévoir dans votre budget.",
        'They come back regularly but are not declared as bills: declaring them lets your budget plan for them.',
      );
  String patternLine(String amount, String frequency, int count) => _t(
        '$amount ${frequency == 'WEEKLY' ? 'par semaine' : 'par mois'} · $count fois',
        '$amount ${frequency == 'WEEKLY' ? 'a week' : 'a month'} · $count times',
      );
  String get declareAsCharge => _t('Déclarer comme charge', 'Declare as a bill');
  String get smallPurchasesTitle => _t('Petits achats répétés', 'Small repeated purchases');
  String smallPurchasesLine(String count, String typical, String total) => _t(
        'Environ $count achats par mois (souvent $typical) : $total par mois au total',
        'About $count purchases a month (often $typical): $total a month in total',
      );
  String smallThresholdNote(String amount) =>
      _t('« Petit » = $amount ou moins, d\'après vos propres dépenses.', '“Small” = $amount or less, based on your own spending.');
  String get unusualTitle => _t('Dépenses inhabituelles', 'Unusual expenses');
  String unusualLine(String amount, String date, String times, String usual) => _t(
        '$amount le $date, soit $times fois le montant habituel ($usual)',
        '$amount on $date, $times times the usual amount ($usual)',
      );
  String get unusualNote => _t(
        'Un achat important de temps en temps est souvent normal : c\'est simplement à vérifier.',
        'A big purchase now and then is often normal: it is just worth a look.',
      );
  String get opportunitiesTitle => _t("Pistes d'économie", 'Ideas to save');
  String opportunityLine(int pct, String saving, String monthly) => _t(
        'Réduire de $pct % : environ $saving par mois (sur $monthly)',
        'Cutting by $pct%: about $saving a month (out of $monthly)',
      );
  String get opportunitiesNote => _t(
        "Seulement des catégories non essentielles. L'alimentation, le logement, la santé ou la scolarité ne sont jamais concernés.",
        'Only non-essential categories. Food, housing, health or school are never included.',
      );
  String get opportunitiesNone => _t(
        "Aucune piste particulière : vos dépenses non essentielles restent modestes.",
        'No particular idea: your non-essential spending stays modest.',
      );
  String get nothingToReport => _t('Rien à signaler.', 'Nothing to report.');
  String analysisHypothesis(String code, String value) {
    switch (code) {
      case 'WINDOW_DAYS':
        return _t('Calcul sur les $value derniers jours.', 'Worked out over the last $value days.');
      case 'ESSENTIALS_PROTECTED':
        return _t(
          "Les catégories essentielles ne reçoivent jamais de piste d'économie.",
          'Essential categories never get a saving idea.',
        );
      case 'ESTIMATE_NOT_GUARANTEED':
        return _t("Les économies indiquées sont des estimations, pas des résultats garantis.", 'Savings shown are estimates, not guaranteed results.');
      case 'SMALL_THRESHOLD':
        return smallThresholdNote(value);
      case 'TRENDS_NEED_60_DAYS':
        return _t('Les hausses par catégorie demandent 60 jours d\'historique.', 'Category rises need 60 days of history.');
      case 'HISTORY_TOO_SHORT':
        return _t("Il faut au moins $value jours d'historique.", 'At least $value days of history are needed.');
      default:
        return value.isEmpty ? code : '$code : $value';
    }
  }

  String get seeAnalysis => _t('Analyser mes habitudes', 'Analyse my habits');

  // ---------------------------------------------------------------- Revenus (étape 10)
  String incomeFrequencyLabel(String code) {
    switch (code) {
      case 'MONTHLY':
        return _t('Chaque mois', 'Every month');
      case 'WEEKLY':
        return _t('Chaque semaine', 'Every week');
      case 'DAILY':
        return _t('Chaque jour', 'Every day');
      case 'IRREGULAR':
        return _t('Variable, irrégulier', 'Variable, irregular');
      default:
        return _t('Pas de revenu régulier', 'No regular income');
    }
  }

  String incomeSourceLabel(String code) {
    switch (code) {
      case 'SALARY':
        return _t('Salaire', 'Salary');
      case 'SCHOLARSHIP':
        return _t('Bourse ou allocation', 'Scholarship or allowance');
      case 'FAMILY_SUPPORT':
        return _t('Aide familiale', 'Family support');
      case 'BUSINESS':
        return _t('Activité commerciale', 'Business');
      case 'SIDE_ACTIVITY':
        return _t('Activité secondaire', 'Side activity');
      default:
        return _t('Autre', 'Other');
    }
  }

  String incomeStepTitle(String? situation) {
    switch (situation) {
      case 'EMPLOYEE':
        return _t('Parlons de votre salaire', "Let's talk about your salary");
      case 'STUDENT':
        return _t('Quelles sont vos ressources ?', 'What are your resources?');
      case 'ENTREPRENEUR':
      case 'FREELANCE':
        return _t('Comment arrivent vos encaissements ?', 'How does your money come in?');
      case 'UNEMPLOYED':
        return _t("Avez-vous des aides ou des rentrées d'argent ?", 'Do you have any support or money coming in?');
      default:
        return _t('Parlons de vos revenus', "Let's talk about your income");
    }
  }

  String get incomeStepSubtitle => _t(
        'Facultatif. Cela aide beWise à adapter votre budget et ses conseils. Vous pourrez le modifier plus tard.',
        'Optional. It helps beWise adapt your budget and its advice. You can change it later.',
      );
  String get incomeFrequencyTitle => _t("À quel rythme recevez-vous de l'argent ?", 'How often do you receive money?');
  String usualIncomeLabel(String? frequency) => frequency == 'IRREGULAR'
      ? _t('En moyenne par mois (facultatif)', 'On average per month (optional)')
      : _t('Montant habituel par mois (facultatif)', 'Usual amount per month (optional)');
  String get paydayLabel => _t('Jour de paie habituel', 'Usual payday');
  String paydayValue(int day) => _t('Le $day du mois', 'On day $day of the month');
  String get paydayNone => _t('Non précisé', 'Not specified');
  String get incomeSourcesTitle => _t('Vos sources de revenus', 'Your sources of income');
  String get myIncome => _t('Mes revenus', 'My income');
  String get incomeAnswersTitle => _t('Vos réponses', 'Your answers');
  String get incomeSaved => _t('Réponses enregistrées', 'Answers saved');
  String get budgetFromPayday =>
      _t('Date du prochain revenu tirée de votre jour de paie.', 'Next income date taken from your payday.');

  String get incomeIntro => _t(
        "Quand les revenus varient, beWise vous aide à vivre sur un revenu prudent et à mettre de côté pendant les bons mois.",
        'When income varies, beWise helps you live on a prudent income and set money aside in good months.',
      );
  String get incomeError => _t("Impossible de charger l'analyse des revenus.", "Couldn't load the income analysis.");
  String get incomeHistoryShort => _t(
        "Pas encore assez de revenus enregistrés pour analyser leur rythme. Indiquez votre revenu habituel : il servira de référence en attendant.",
        'Not enough income recorded yet to analyse its rhythm. Enter your usual income: it will serve as a reference meanwhile.',
      );
  String regularityLabel(String code) {
    switch (code) {
      case 'STABLE':
        return _t('Revenus réguliers', 'Regular income');
      case 'VARIABLE':
        return _t('Revenus variables', 'Variable income');
      default:
        return _t('Revenus très variables', 'Very variable income');
    }
  }

  String incomeAverageLine(String average, String low, String high) =>
      _t('En moyenne $average par mois (de $low à $high)', 'On average $average a month (from $low to $high)');
  String incomeEntriesLine(String count) =>
      _t("Environ $count entrées d'argent par mois", 'About $count payments in a month');
  String get referenceIncomeTitle => _t('Revenu de référence prudent', 'Prudent reference income');
  String get referenceIncomeExplain => _t(
        "Un mois « plutôt mauvais » parmi ceux observés (le 2e plus bas) : en vivant sur ce montant, les mauvais mois ne vous prennent pas au dépourvu.",
        'A “rather bad” month among those observed (the 2nd lowest): living on this amount, bad months do not catch you off guard.',
      );
  String get referenceFromDeclared => _t(
        "D'après le revenu habituel que vous avez indiqué (pas encore assez d'historique).",
        'Based on the usual income you entered (not enough history yet).',
      );
  String referenceDailyLine(String amount) =>
      _t("Après l'essentiel, cela laisse environ $amount par jour.", 'After essentials, this leaves about $amount a day.');
  String get lowIncomeTitle => _t('Période de faibles revenus', 'Low-income period');
  String get lowIncomeBody => _t(
        'Ces 30 derniers jours, vos revenus sont nettement sous votre référence. Priorité aux dépenses essentielles ci-dessous ; vous pouvez aussi revoir vos objectifs.',
        'Over the last 30 days, your income is well below your reference. Essentials below come first; you can also review your goals.',
      );
  String get essentialsTitle => _t('Vos dépenses essentielles, par priorité', 'Your essential spending, by priority');
  String essentialKind(String code) {
    switch (code) {
      case 'CHARGE':
        return _t('Charge', 'Bill');
      case 'DEBT':
        return _t('Échéance de dette', 'Debt payment');
      default:
        return _t('Dépenses courantes', 'Everyday spending');
    }
  }

  String get essentialCovered => _t('couverte', 'covered');
  String get essentialNotCovered => _t('non couverte par le revenu prudent', 'not covered by the prudent income');
  String essentialTotal(String amount) => _t('Total essentiel : $amount par mois', 'Essentials total: $amount a month');
  String get reserveTitle => _t('Réserve de sécurité', 'Safety reserve');
  String reserveTarget(String target, int months) => _t(
        'Objectif conseillé : $target ($months mois de dépenses essentielles)',
        'Suggested target: $target ($months months of essential spending)',
      );
  String reserveCurrent(String amount) => _t('Déjà de côté : $amount', 'Already set aside: $amount');
  String reserveSuggest(String amount) => _t(
        'Le dernier mois a rapporté $amount de plus que votre référence : le mettre de côté rapprocherait votre réserve.',
        'Last month brought $amount more than your reference: setting it aside would grow your reserve.',
      );
  String get reserveNoSurplus => _t(
        'Les bons mois, mettez de côté ce qui dépasse votre revenu de référence.',
        'In good months, set aside what goes beyond your reference income.',
      );
  String get createReserve => _t('Créer ma réserve de sécurité', 'Create my safety reserve');
  String get reserveGoalName => _t('Réserve de sécurité', 'Safety reserve');
  String get goalPlanTitle => _t('Vos objectifs et vos revenus', 'Your goals and your income');
  String goalPlanFits(String capacity, String required) => _t(
        "Vos objectifs demandent $required par mois : votre revenu prudent le permet (il reste $capacity après l'essentiel).",
        'Your goals need $required a month: your prudent income allows it ($capacity left after essentials).',
      );
  String goalPlanShort(String capacity, String required) => _t(
        "Vos objectifs demandent $required par mois, mais il ne reste que $capacity après l'essentiel avec votre revenu prudent.",
        'Your goals need $required a month, but only $capacity is left after essentials with your prudent income.',
      );
  String goalProposalLine(String name, String current, String proposed, String monthly) => _t(
        '« $name » : repousser au $proposed ($monthly par mois) au lieu du $current',
        '“$name”: move to $proposed ($monthly a month) instead of $current',
      );
  String get acceptProposal => _t('Accepter', 'Accept');
  String get proposalAccepted => _t('Échéance mise à jour', 'Deadline updated');
  String get goalPlanConsent => _t(
        "beWise ne modifie rien sans votre accord : chaque proposition ne s'applique que si vous l'acceptez.",
        'beWise changes nothing without your consent: each proposal only applies if you accept it.',
      );
  String incomeHypothesis(String code, String value) {
    switch (code) {
      case 'MONTHS_OBSERVED':
        return _t('Analyse sur $value mois.', 'Analysis over $value months.');
      case 'REFERENCE_RULE':
        return _t('Revenu de référence : le 2e mois le plus bas observé.', 'Reference income: the 2nd lowest month observed.');
      case 'REFERENCE_FROM_DECLARED':
        return _t('Référence : votre revenu habituel déclaré ($value).', 'Reference: your declared usual income ($value).');
      case 'ESSENTIALS_FIRST':
        return _t('Les dépenses essentielles passent en premier.', 'Essential spending comes first.');
      case 'RESERVE_MONTHS':
        return _t('Réserve conseillée : $value mois de dépenses essentielles.', 'Suggested reserve: $value months of essential spending.');
      case 'GOALS_NEED_CONSENT':
        return _t("Aucun objectif n'est modifié sans votre accord.", 'No goal is changed without your consent.');
      case 'HISTORY_TOO_SHORT':
        return _t("Il faut au moins $value jours d'historique.", 'At least $value days of history are needed.');
      default:
        return value.isEmpty ? code : '$code : $value';
    }
  }

  // ---------------------------------------------------------------- Administration (étape 11)
  String get adminPrivacyNote => _t(
        'Espace administrateur : vous gérez des comptes et des statistiques globales. Les données financières des utilisateurs restent privées.',
        'Admin area: you manage accounts and global statistics. Users\' financial data stays private.',
      );
  String get adminTabOverview => _t('Vue globale', 'Overview');
  String get adminTabUsers => _t('Utilisateurs', 'Users');
  String get adminTabCategories => _t('Catégories', 'Categories');
  String get adminTabSettings => _t('Paramètres', 'Settings');
  String get adminTabAudit => _t('Journal', 'Activity log');
  String get adminError => _t('Impossible de charger ces informations.', "Couldn't load this information.");
  String adminActionError(ApiException e) {
    if (e.isNetwork) return errNetwork;
    switch (e.statusCode) {
      case 400:
        return _t('Vous ne pouvez pas modifier votre propre compte.', 'You cannot change your own account.');
      case 403:
        return _t('Accès réservé aux administrateurs.', 'Administrators only.');
      case 404:
        return _t('Ce compte n\'existe plus.', 'This account no longer exists.');
      case 409:
        return _t('Une catégorie commune porte déjà ce nom.', 'A common category already has this name.');
      case 422:
        return _t('Valeur invalide.', 'Invalid value.');
      default:
        return errGeneric;
    }
  }

  String statLabel(String code) {
    switch (code) {
      case 'users_total':
        return _t('Comptes', 'Accounts');
      case 'users_active':
        return _t('Actifs', 'Active');
      case 'users_suspended':
        return _t('Suspendus', 'Suspended');
      case 'admins':
        return _t('Administrateurs', 'Administrators');
      case 'new_users_30d':
        return _t('Nouveaux (30 j)', 'New (30 d)');
      case 'active_users_30d':
        return _t('Connectés (30 j)', 'Signed in (30 d)');
      case 'onboarding_completed':
        return _t('Configuration terminée', 'Setup completed');
      case 'transactions_total':
        return _t('Opérations', 'Transactions');
      case 'transactions_30d':
        return _t('Opérations (30 j)', 'Transactions (30 d)');
      case 'goals_active':
        return _t('Objectifs actifs', 'Active goals');
      case 'debts_open':
        return _t('Dettes et créances', 'Debts and loans');
      case 'active_24h':
        return _t('Actifs (24 h)', 'Active (24 h)');
      case 'active_7d':
        return _t('Actifs (7 j)', 'Active (7 d)');
      case 'active_sessions':
        return _t('Appareils connectés', 'Signed-in devices');
      case 'login_failed':
        return _t('Échecs de connexion', 'Failed sign-ins');
      case 'login_blocked':
        return _t('Connexions bloquées', 'Blocked sign-ins');
      case 'password_resets':
        return _t('Codes « mot de passe oublié »', '"Forgot password" codes');
      case 'password_changed':
        return _t('Mots de passe changés', 'Passwords changed');
      case 'two_factor_enabled':
        return _t('Double authentification', 'Two-step verification');
      default:
        return _t('Charges récurrentes', 'Recurring bills');
    }
  }

  String get signupsTitle => _t('Inscriptions par mois', 'Sign-ups per month');
  String get onlineNowTitle => _t('Connectés maintenant', 'Online now');
  String get onlineNowHelp =>
      _t('Comptes actifs dans l\'application ces 5 dernières minutes', 'Accounts active in the app in the last 5 minutes');
  String get adminAccountsTitle => _t('Inscriptions et comptes', 'Sign-ups and accounts');
  String get adminUsageTitle => _t('Utilisation', 'Usage');
  String get adminSecurityTitle => _t('Sécurité (dernières 24 h)', 'Security (last 24 h)');
  String get adminSituationsTitle => _t('Situation des utilisateurs', 'Users\' situation');
  String get situationNotSet => _t('Pas encore renseignée', 'Not set yet');
  String get adminOnlineHelp => _t(
        'Tirez vers le bas pour actualiser. « Actif » = a utilisé l\'application (pas seulement ouvert une session).',
        'Pull down to refresh. "Active" = used the app (not just signed in).',
      );
  String get onlineBadge => _t('En ligne', 'Online');
  String lastSeen(String date) => _t('Dernière activité : $date', 'Last active: $date');
  String get usersSearchHint => _t('Rechercher un email', 'Search an email');
  String get userSuspendedBadge => _t('Suspendu', 'Suspended');
  String get adminBadge => _t('Admin', 'Admin');
  String lastLogin(String date) => _t('Dernière connexion : $date', 'Last sign-in: $date');
  String get neverLoggedIn => _t('Jamais connecté', 'Never signed in');
  String get suspendUser => _t('Suspendre', 'Suspend');
  String get reactivateUser => _t('Réactiver', 'Reactivate');
  String get suspendConfirmTitle => _t('Suspendre ce compte ?', 'Suspend this account?');
  String get suspendConfirmBody => _t(
        'La personne sera déconnectée et ne pourra plus se connecter jusqu\'à sa réactivation. Ses données sont conservées.',
        'The person will be signed out and cannot sign in until reactivated. Their data is kept.',
      );
  String get userStatusChanged => _t('Statut mis à jour', 'Status updated');
  String get supportAccess => _t('Accès support', 'Support access');
  String get supportReasonTitle => _t('Pourquoi accéder à ce compte ?', 'Why access this account?');
  String get supportReasonBody => _t(
        'Cet accès exceptionnel est enregistré dans le journal avec votre motif. Vous ne verrez aucun montant.',
        'This exceptional access is recorded in the log with your reason. You will not see any amount.',
      );
  String get supportReasonLabel => _t('Motif (10 caractères minimum)', 'Reason (at least 10 characters)');
  String get supportReasonTooShort => _t('Précisez le motif (10 caractères minimum).', 'Give a reason (at least 10 characters).');
  String get supportAccessAction => _t('Accéder', 'Access');
  String supportCounts(int tx, int goals, int debts, int charges) => _t(
        'Opérations : $tx · Objectifs : $goals · Dettes et créances : $debts · Charges : $charges',
        'Transactions: $tx · Goals: $goals · Debts and loans: $debts · Bills: $charges',
      );
  String supportOnboarding(bool done) =>
      done ? _t('Configuration terminée', 'Setup completed') : _t('Configuration non terminée', 'Setup not completed');
  String supportActivity(String first, String last) =>
      _t('Activité du $first au $last', 'Activity from $first to $last');
  String get noUsersFound => _t('Aucun compte trouvé.', 'No account found.');
  String get adminCategoriesNote =>
      _t('Catégories communes, proposées à tous les utilisateurs.', 'Common categories, offered to every user.');
  String settingLabel(String key) {
    switch (key) {
      case 'default_currency':
        return _t('Devise par défaut des nouveaux comptes', 'Default currency for new accounts');
      case 'default_language':
        return _t('Langue par défaut des nouveaux comptes', 'Default language for new accounts');
      case 'charge_due_soon_days':
        return _t('Alerte « charge bientôt due » : jours avant', '“Bill due soon” alert: days before');
      case 'debt_due_soon_days':
        return _t('Alerte « échéance de dette proche » : jours avant', '“Debt payment due soon” alert: days before');
      case 'low_budget_ratio_pct':
        return _t('Alerte « budget serré » : % de la dépense moyenne', '“Tight budget” alert: % of average spending');
      case 'goal_risk_days':
        return _t('Alerte « objectif à risque » : jours avant l\'échéance', '“Goal at risk” alert: days before the deadline');
      case 'notifications_enabled':
        return _t('Notifications (à venir)', 'Notifications (coming)');
      default:
        return key;
    }
  }

  String settingRange(int min, int max) => _t('Entre $min et $max', 'Between $min and $max');
  String get settingsSaved => _t('Paramètres enregistrés', 'Settings saved');
  String auditActionLabel(String code) {
    switch (code) {
      case 'USER_REGISTERED':
        return _t('Inscription', 'Sign-up');
      case 'LOGIN_SUCCESS':
        return _t('Connexion', 'Sign-in');
      case 'LOGIN_FAILED':
        return _t('Échec de connexion', 'Failed sign-in');
      case 'LOGIN_BLOCKED':
        return _t('Connexion refusée (compte suspendu)', 'Sign-in refused (suspended)');
      case 'REFRESH_REUSE_DETECTED':
        return _t('Réutilisation de jeton détectée', 'Token reuse detected');
      case 'PASSWORD_RESET_REQUESTED':
        return _t('Mot de passe oublié', 'Password reset requested');
      case 'PASSWORD_RESET_COMPLETED':
        return _t('Mot de passe réinitialisé', 'Password reset');
      case 'ADMIN_USER_STATUS_CHANGED':
        return _t('Statut d\'un compte modifié', 'Account status changed');
      case 'ADMIN_ACCOUNT_CREATED':
        return _t('Compte administrateur créé', 'Admin account created');
      case 'ADMIN_CATEGORY_CREATED':
        return _t('Catégorie commune créée', 'Common category created');
      case 'ADMIN_CATEGORY_UPDATED':
        return _t('Catégorie commune modifiée', 'Common category updated');
      case 'ADMIN_SUPPORT_ACCESS':
        return _t('Accès support à un compte', 'Support access to an account');
      case 'ADMIN_SETTINGS_UPDATED':
        return _t('Paramètres généraux modifiés', 'General settings changed');
      case 'LOGIN_RATE_LIMITED':
        return _t('Connexion bloquée (trop de tentatives)', 'Sign-in blocked (too many attempts)');
      case 'REFRESH_REUSE_GRACE':
        return _t('Session renouvelée deux fois de suite', 'Session refreshed twice in a row');
      case 'PASSWORD_CHANGED':
        return _t('Mot de passe modifié', 'Password changed');
      case 'PASSWORD_CHANGE_FAILED':
        return _t('Mot de passe actuel incorrect', 'Wrong current password');
      case 'PASSWORD_RESET_FAILED':
        return _t('Mauvais code de réinitialisation', 'Wrong reset code');
      case 'PASSWORD_RESET_THROTTLED':
        return _t('Mot de passe oublié : limite atteinte', 'Password reset: limit reached');
      case 'TWO_FACTOR_ENABLED':
        return _t('Double authentification activée', 'Two-step verification turned on');
      case 'TWO_FACTOR_DISABLED':
        return _t('Double authentification désactivée', 'Two-step verification turned off');
      default:
        return code;
    }
  }

  String get auditFilterAll => _t('Toutes les actions', 'All actions');
  String auditBy(String email) => _t('par $email', 'by $email');
  String auditOn(String email) => _t('sur $email', 'on $email');
  String auditReason(String reason) => _t('Motif : $reason', 'Reason: $reason');
  String get auditEmpty => _t('Aucune entrée.', 'No entries.');

  // Connexion avec code (étape 12)
  String get otpLabel => _t('Code de vérification', 'Verification code');
  String get otpHelp => _t(
        'Ouvrez votre application d\'authentification et saisissez le code à 6 chiffres affiché pour beWise.',
        'Open your authenticator app and enter the 6-digit code shown for beWise.',
      );
  String get otpRequired => _t('Saisissez les 6 chiffres', 'Enter the 6 digits');
  String get verify => _t('Vérifier', 'Verify');
  String get otpCancel => _t('Utiliser un autre compte', 'Use another account');

  // Double authentification
  String get twoFactorTitle => _t('Double authentification', 'Two-step verification');
  String get twoFactorOn => _t('Activée', 'On');
  String get twoFactorOff => _t('Désactivée', 'Off');
  String get twoFactorIntro => _t(
        'En plus de votre mot de passe, un code à 6 chiffres qui change toutes les 30 secondes vous sera demandé à la connexion. '
            'Même si quelqu\'un découvre votre mot de passe, il ne pourra pas entrer sans votre téléphone.',
        'Besides your password, you\'ll be asked for a 6-digit code that changes every 30 seconds. '
            'Even if someone learns your password, they can\'t sign in without your phone.',
      );
  String get twoFactorRequiredNote => _t(
        'Obligatoire pour les administrateurs : l\'administration reste fermée tant qu\'elle n\'est pas activée.',
        'Required for administrators: the admin area stays closed until it is on.',
      );
  String get twoFactorStart => _t('Configurer', 'Set up');
  String get twoFactorStep1 => _t(
        '1. Installez une application d\'authentification (Google Authenticator, Microsoft Authenticator, FreeOTP...).',
        '1. Install an authenticator app (Google Authenticator, Microsoft Authenticator, FreeOTP...).',
      );
  String get twoFactorStep2 => _t(
        '2. Dans l\'application, ajoutez un compte « avec une clé de configuration » et saisissez celle-ci (type : basé sur le temps) :',
        '2. In the app, add an account "with a setup key" and enter this one (type: time-based):',
      );
  String get twoFactorStep3 => _t('3. Saisissez le code affiché pour confirmer.', '3. Enter the code shown to confirm.');
  String get copyKey => _t('Copier la clé', 'Copy key');
  String get copied => _t('Copié', 'Copied');
  String get twoFactorEnable => _t('Activer', 'Turn on');
  String get twoFactorDisable => _t('Désactiver', 'Turn off');
  String get twoFactorDisableHelp => _t(
        'Pour désactiver, saisissez un code de votre application : un voleur de session ne peut pas retirer la protection.',
        'To turn it off, enter a code from your app: someone who stole your session can\'t remove the protection.',
      );
  String get twoFactorEnabledMsg => _t('Double authentification activée', 'Two-step verification is on');
  String get twoFactorDisabledMsg => _t('Double authentification désactivée', 'Two-step verification is off');
  String get twoFactorLoadError => _t('Impossible de charger ce réglage.', "Couldn't load this setting.");
  String get admin2faRequired => _t(
        'Pour protéger les comptes, l\'administration exige la double authentification sur votre compte.',
        'To protect accounts, the admin area requires two-step verification on your account.',
      );
  String get admin2faAction => _t('Activer la double authentification', 'Turn on two-step verification');

  // Changer son mot de passe (connecté)
  String get passwordSetting => _t('Mot de passe', 'Password');
  String get changePasswordTitle => _t('Changer le mot de passe', 'Change password');
  String get changePasswordIntro => _t(
        'Vos autres appareils seront déconnectés, et un email de confirmation sera envoyé à votre adresse.',
        'Your other devices will be signed out, and a confirmation email will be sent to your address.',
      );
  String get currentPassword => _t('Mot de passe actuel', 'Current password');
  String get forgotCurrentPassword =>
      _t('Mot de passe actuel oublié ? Recevoir un code par email', 'Forgot your current password? Get a code by email');
  String codeSentTo(String email) => _t(
        'Un code à 6 chiffres a été envoyé à $email (valable 30 minutes, pensez aux courriers indésirables).',
        'A 6-digit code was sent to $email (valid for 30 minutes, check your spam folder too).',
      );
  String get resendCodeShort => _t('Renvoyer le code', 'Resend the code');
  String get useCurrentPassword => _t('Utiliser mon mot de passe actuel', 'Use my current password');
  String get passwordChanged => _t(
        'Mot de passe modifié. Un email de confirmation vous a été envoyé.',
        'Password changed. A confirmation email has been sent to you.',
      );
  String get errWrongCurrentPassword => _t('Mot de passe actuel incorrect.', 'Incorrect current password.');
  String changePasswordError(ApiException e) {
    if (e.isNetwork) return errNetwork;
    if (e.statusCode == 429) return tooManyAttempts(e.retryAfter);
    if (e.code == 'WRONG_PASSWORD') return errWrongCurrentPassword;
    if (e.code == 'INVALID_CODE') return errInvalidReset;
    return e.statusCode == 422 ? errInvalidData : errGeneric;
  }

  // Guide d'utilisation
  String get guideTitle => _t("Guide d'utilisation", 'User guide');
  String get guideIntro => _t(
        "Touchez une rubrique pour voir comment elle fonctionne. Vous pouvez revenir ici à tout moment depuis « Plus ».",
        'Tap a topic to see how it works. You can come back here anytime from "More".',
      );

  // Adresse du serveur (écran de connexion)
  String serverLabel(String address) => _t('Serveur : $address', 'Server: $address');
  String get serverTitle => _t('Adresse du serveur', 'Server address');
  String get serverHelp => _t(
        "L'adresse de l'ordinateur où tourne le serveur beWise, avec le port. Sur le même Wi-Fi, c'est l'adresse IP locale du PC (commande ipconfig sous Windows), par exemple http://192.168.1.20:8000.",
        'The address of the computer running the beWise server, with the port. On the same Wi-Fi, it is the PC\'s local IP address (ipconfig on Windows), for example http://192.168.1.20:8000.',
      );
  String get serverFieldLabel => _t('Adresse', 'Address');
  String get serverCheckAndSave => _t('Vérifier et enregistrer', 'Check and save');
  String get serverInvalid => _t('Adresse invalide. Exemple : http://192.168.1.20:8000', 'Invalid address. Example: http://192.168.1.20:8000');
  String get serverUnreachable => _t(
        "Aucun serveur beWise ne répond à cette adresse. Vérifiez que le serveur est lancé, que le téléphone est sur le même Wi-Fi que le PC, et que le pare-feu Windows autorise le port 8000.",
        'No beWise server answers at this address. Check that the server is running, that the phone is on the same Wi-Fi as the PC, and that the Windows firewall allows port 8000.',
      );
  String get serverSaved => _t('Adresse du serveur enregistrée', 'Server address saved');
}
