import '../network/api_failure.dart';

/// Tous les textes de l'application, en français et en anglais.
/// Voix : phrases courtes, verbes d'action, les erreurs disent quoi faire (jamais d'excuses).
class Strings {
  const Strings(this.isEn);

  final bool isEn;

  String get localeCode => isEn ? 'en' : 'fr';

  String _t(String fr, String en) => isEn ? en : fr;

  // ---------- Général ----------
  String get tagline => _t('Votre argent, en clair.', 'Your money, made clear.');
  String get retry => _t('Réessayer', 'Try again');
  String get cancel => _t('Annuler', 'Cancel');
  String get back => _t('Retour', 'Back');
  String get next => _t('Continuer', 'Continue');
  String get finish => _t('Terminer', 'Finish');
  String get loading => _t('Chargement…', 'Loading…');

  // ---------- Connexion et inscription ----------
  String get loginTitle => _t('Connexion', 'Sign in');
  String get email => _t('Adresse e-mail', 'Email address');
  String get password => _t('Mot de passe', 'Password');
  String get signIn => _t('Se connecter', 'Sign in');
  String get forgotPassword => _t('Mot de passe oublié ?', 'Forgot your password?');
  String get newHere => _t('Nouveau sur beWise ?', 'New to beWise?');
  String get createAccount => _t('Créer un compte', 'Create an account');
  String get registerTitle => _t('Créer votre compte', 'Create your account');
  String get passwordHelper => _t('8 caractères minimum', 'At least 8 characters');
  String get signUp => _t('Créer mon compte', 'Create my account');
  String get alreadyHaveAccount => _t("J'ai déjà un compte", 'I already have an account');
  String get showPassword => _t('Afficher le mot de passe', 'Show password');
  String get hidePassword => _t('Masquer le mot de passe', 'Hide password');

  String get emailRequired => _t('Saisissez votre adresse e-mail.', 'Enter your email address.');
  String get emailInvalid =>
      _t("Cette adresse e-mail n'est pas valide.", 'This email address is not valid.');
  String get passwordRequired => _t('Saisissez votre mot de passe.', 'Enter your password.');
  String get passwordTooShort => _t(
      'Le mot de passe doit contenir au moins 8 caractères.', 'Your password needs at least 8 characters.');

  // ---------- Mot de passe oublié ----------
  String get forgotTitle => _t('Mot de passe oublié', 'Forgot your password');
  String get forgotIntro => _t(
      'Saisissez votre e-mail. Nous vous envoyons un lien pour choisir un nouveau mot de passe.',
      'Enter your email. We will send you a link to choose a new password.');
  String get sendLink => _t('Envoyer le lien', 'Send the link');
  String get forgotSent => _t(
      "Si un compte existe pour cet e-mail, un lien de réinitialisation vient d'être envoyé.",
      'If an account exists for this email, a reset link has just been sent.');
  String get haveCode => _t("J'ai reçu un code", 'I have a code');
  String get resetTitle => _t('Nouveau mot de passe', 'New password');
  String get resetIntro => _t('Collez le code reçu, puis choisissez un nouveau mot de passe.',
      'Paste the code you received, then choose a new password.');
  String get resetCode => _t('Code de réinitialisation', 'Reset code');
  String get codeRequired => _t('Collez le code reçu.', 'Paste the code you received.');
  String get newPassword => _t('Nouveau mot de passe', 'New password');
  String get resetAction => _t('Changer le mot de passe', 'Change password');
  String get resetDone => _t('Mot de passe modifié. Connectez-vous avec le nouveau.',
      'Password changed. Sign in with the new one.');
  String get resetInvalid => _t('Ce code est invalide ou expiré. Demandez un nouveau lien.',
      'This code is invalid or has expired. Request a new link.');

  // ---------- Erreurs ----------
  String get invalidCredentials => _t('E-mail ou mot de passe incorrect. Vérifiez vos informations.',
      'Incorrect email or password. Check your details.');
  String get accountDisabled => _t('Accès refusé. Ce compte est peut-être désactivé : contactez le support.',
      'Access denied. This account may be disabled: contact support.');
  String get emailTaken => _t(
      'Un compte existe déjà avec cet e-mail. Connectez-vous ou réinitialisez votre mot de passe.',
      'An account already exists with this email. Sign in or reset your password.');
  String get nameTaken => _t('Une catégorie porte déjà ce nom.', 'A category already has this name.');
  String get offline => _t('Impossible de joindre le serveur. Vérifiez votre connexion, puis réessayez.',
      'Cannot reach the server. Check your connection, then try again.');
  String get serverError => _t('Le service rencontre un problème. Réessayez dans un instant.',
      'The service is having trouble. Try again in a moment.');
  String get invalidInput => _t('Certaines informations ne sont pas valides. Corrigez-les, puis réessayez.',
      'Some details are not valid. Fix them, then try again.');
  String get unknownError => _t('Une erreur inattendue est survenue. Réessayez.',
      'Something unexpected happened. Try again.');

  String failure(ApiFailure f, {String? conflict}) => switch (f.kind) {
        FailureKind.network => offline,
        FailureKind.unauthorized => invalidCredentials,
        FailureKind.forbidden => accountDisabled,
        FailureKind.conflict => conflict ?? invalidInput,
        FailureKind.badRequest || FailureKind.validation => invalidInput,
        FailureKind.server => serverError,
        FailureKind.notFound || FailureKind.unknown => unknownError,
      };

  // ---------- Onboarding ----------
  String stepOf(int n, int total) => _t('Étape $n sur $total', 'Step $n of $total');
  String get situationTitle => _t('Quelle est votre situation ?', 'What is your situation?');
  String get situationHint => _t('Nous adaptons les questions sur vos revenus à votre profil.',
      'We tailor the questions about your income to your profile.');

  String situationLabel(String key) => switch (key) {
        'student' => _t('Étudiant', 'Student'),
        'employee' => _t('Salarié', 'Employee'),
        'entrepreneur' => _t('Entrepreneur ou commerçant', 'Entrepreneur or shop owner'),
        'freelance' => _t('Indépendant ou freelance', 'Self-employed or freelance'),
        'unemployed' => _t('Sans emploi', 'Not working'),
        _ => _t('Autre situation', 'Other situation'),
      };

  String get balanceTitle => _t("Combien d'argent avez-vous aujourd'hui ?", 'How much money do you have today?');
  String get balanceHint => _t(
      'Additionnez vos espèces, votre Mobile Money et votre banque. Ce solde de départ sert de base à tous vos calculs.',
      'Add up your cash, mobile money and bank. This starting balance is the base for all your figures.');
  String get balanceLabel => _t('Solde de départ', 'Starting balance');
  String get balanceDateLabel => _t('Date de ce solde', 'Date of this balance');

  String incomeTitle(String? situationKey) => switch (situationKey) {
        'student' => _t('Quand attendez-vous votre prochaine bourse ou aide ?',
            'When do you expect your next scholarship or allowance?'),
        'employee' => _t('Quand tombe votre prochain salaire ?', 'When is your next salary due?'),
        'entrepreneur' || 'freelance' => _t(
            'Quand prévoyez-vous votre prochain encaissement ?', 'When do you expect your next payment?'),
        'unemployed' => _t("Une entrée d'argent est-elle prévue ?", 'Is any money coming in soon?'),
        _ => _t('Quand attendez-vous votre prochain revenu ?', 'When do you expect your next income?'),
      };

  String get incomeHint => _t(
      'Facultatif. Cette date permet de calculer ce que vous pouvez dépenser par jour. Vous pourrez la modifier plus tard.',
      'Optional. This date lets us work out what you can spend per day. You can change it later.');
  String get chooseDate => _t('Choisir une date', 'Choose a date');
  String get removeDate => _t('Retirer la date', 'Remove the date');

  // ---------- Accueil ----------
  String get hello => _t('Bonjour', 'Hello');
  String get startingBalance => _t('Solde de départ', 'Starting balance');
  String asOf(String date) => _t('au $date', 'as of $date');
  String nextIncome(String date) => _t('Prochain revenu : $date', 'Next income: $date');
  String daysUntil(int n) {
    if (n < 0) return _t('date dépassée', 'date has passed');
    if (n == 0) return _t("aujourd'hui", 'today');
    if (n == 1) return _t('demain', 'tomorrow');
    return _t('dans $n jours', 'in $n days');
  }

  String get comingTitle => _t('Vos opérations arrivent bientôt', 'Your transactions are coming soon');
  String get comingBody => _t(
      'La saisie des revenus et des dépenses sera disponible très prochainement. En attendant, organisez vos catégories.',
      'Recording income and expenses will be available very soon. Meanwhile, organise your categories.');
  String get logout => _t('Se déconnecter', 'Sign out');
  String get menu => _t('Menu', 'Menu');

  // ---------- Catégories ----------
  String get categories => _t('Catégories', 'Categories');
  String get viewCategories => _t('Voir mes catégories', 'View my categories');
  String get expenses => _t('Dépenses', 'Expenses');
  String get incomes => _t('Revenus', 'Income');
  String get predefined => _t('Prédéfinies', 'Predefined');
  String get personal => _t('Personnelles', 'Personal');
  String get noPersonal => _t(
      'Aucune catégorie personnelle. Ajoutez-en une pour suivre ce qui compte pour vous.',
      'No personal categories yet. Add one to track what matters to you.');
  String get newCategory => _t('Nouvelle catégorie', 'New category');
  String newCategoryOf(bool expense) =>
      expense ? _t('Nouvelle catégorie de dépense', 'New expense category') : _t('Nouvelle catégorie de revenu', 'New income category');
  String get categoryName => _t('Nom de la catégorie', 'Category name');
  String get categoryNameRequired => _t('Saisissez un nom.', 'Enter a name.');
  String get add => _t('Ajouter', 'Add');
  String get activeLabel => _t('Active', 'Active');

  String categoryLabel(String? code, String fallback) {
    final label = switch (code) {
      'food' => _t('Alimentation', 'Food'),
      'transport' => _t('Transport', 'Transport'),
      'housing' => _t('Logement et loyer', 'Housing and rent'),
      'utilities' => _t('Électricité et eau', 'Electricity and water'),
      'communication' => _t('Communication', 'Communication'),
      'health' => _t('Santé', 'Health'),
      'education' => _t('Éducation et scolarité', 'Education and school fees'),
      'subscriptions' => _t('Abonnements', 'Subscriptions'),
      'bills' => _t('Factures', 'Bills'),
      'leisure' => _t('Loisirs', 'Leisure'),
      'debt_repayment' => _t('Remboursements', 'Repayments'),
      'other_expense' => _t('Achats divers', 'Miscellaneous'),
      'salary' => _t('Salaire', 'Salary'),
      'scholarship' => _t('Bourse ou allocation', 'Scholarship or allowance'),
      'family_support' => _t('Aide familiale', 'Family support'),
      'business' => _t('Activité commerciale ou indépendante', 'Business or freelance income'),
      'side_activity' => _t('Activité secondaire', 'Side activity'),
      'other_income' => _t('Autres revenus', 'Other income'),
      _ => null,
    };
    return label ?? fallback;
  }
}
