import 'package:flutter/material.dart';

/// Texte bilingue (français, anglais).
typedef Bilingual = (String fr, String en);

/// Une rubrique du guide : un titre, une phrase de résumé, des points concrets.
class GuideSection {
  const GuideSection({required this.icon, required this.title, required this.summary, required this.points});

  final IconData icon;
  final Bilingual title;
  final Bilingual summary;
  final List<Bilingual> points;
}

/// Guide d'utilisation (Plus > Guide d'utilisation). Écrit pour quelqu'un qui découvre l'application.
const guideSections = <GuideSection>[
  GuideSection(
    icon: Icons.flag_outlined,
    title: ('Bien démarrer', 'Getting started'),
    summary: (
      'beWise vous aide à savoir, chaque jour, combien vous pouvez dépenser sans vous mettre en difficulté.',
      'beWise helps you know, every day, how much you can spend without getting into trouble.',
    ),
    points: [
      (
        'À la première connexion, indiquez votre situation (étudiant, salarié, commerçant…), l\'argent dont vous disposez aujourd\'hui, puis vos revenus habituels.',
        'When you first sign in, tell us your situation (student, employee, trader…), how much money you have today, then your usual income.',
      ),
      (
        'beWise vous demande aussi si vous avez des emprunts en cours : ils comptent dans votre budget.',
        'beWise also asks whether you have ongoing loans: they count in your budget.',
      ),
      (
        'Ensuite, enregistrez vos dépenses et vos revenus au fil de l\'eau : plus vos données sont complètes, plus les conseils sont justes.',
        'Then record your spending and income as you go: the more complete your data, the better the advice.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.home_outlined,
    title: ('L\'accueil', 'Home'),
    summary: ('Votre situation en un coup d\'œil.', 'Your situation at a glance.'),
    points: [
      (
        'Le solde : l\'argent réellement disponible (solde de départ + revenus reçus − dépenses).',
        'Balance: the money you really have (starting balance + income received − spending).',
      ),
      (
        'Le budget du jour : ce que vous pouvez dépenser aujourd\'hui en gardant de quoi payer vos charges jusqu\'au prochain revenu.',
        'Today\'s budget: what you can spend today while keeping enough for your bills until your next income.',
      ),
      (
        'La cloche en haut affiche les alertes ; les cartes (prévisions, dettes, objectifs) mènent aux écrans détaillés.',
        'The bell at the top shows alerts; the cards (forecasts, debts, goals) open the detailed screens.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.add_circle_outline_rounded,
    title: ('Enregistrer une opération', 'Recording a transaction'),
    summary: ('Le bouton « + » sur Accueil et Transactions.', 'The "+" button on Home and Transactions.'),
    points: [
      (
        'Choisissez « Une dépense » ou « Un revenu », saisissez le montant, la catégorie et la date.',
        'Choose "An expense" or "Income", enter the amount, category and date.',
      ),
      (
        'Un revenu coché « Revenu attendu, pas encore reçu » n\'est pas compté dans votre solde : beWise reste prudent. Quand l\'argent arrive, ouvrez l\'opération et décochez cette case.',
        'Income ticked "Expected income, not received yet" is not counted in your balance: beWise stays careful. When the money arrives, open the transaction and untick the box.',
      ),
      (
        'Dans Transactions, touchez une opération pour la modifier ou la supprimer ; utilisez la recherche et les filtres pour retrouver une dépense.',
        'In Transactions, tap an entry to edit or delete it; use search and filters to find an expense.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.account_balance_wallet_outlined,
    title: ('Le budget', 'Budget'),
    summary: ('Combien il vous reste vraiment, et pourquoi.', 'How much you really have left, and why.'),
    points: [
      (
        'beWise retire de votre solde les charges à venir (loyer, factures…), les échéances de dettes et l\'argent mis de côté pour vos objectifs.',
        'beWise takes from your balance upcoming bills (rent, utilities…), debt instalments and money set aside for your goals.',
      ),
      (
        'Le reste est divisé par le nombre de jours jusqu\'à votre prochain revenu : c\'est votre budget par jour.',
        'What is left is divided by the number of days until your next income: that is your daily budget.',
      ),
      (
        '« Comment est-il calculé ? » détaille chaque ligne du calcul.',
        '"How is it calculated?" details every line of the calculation.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.event_repeat_outlined,
    title: ('Charges récurrentes', 'Recurring bills'),
    summary: (
      'Les dépenses qui reviennent : loyer, électricité, abonnement, tontine…',
      'Spending that comes back: rent, electricity, subscription, savings club…',
    ),
    points: [
      (
        'Plus > Charges récurrentes : indiquez le montant, la fréquence et la prochaine échéance.',
        'More > Recurring bills: enter the amount, frequency and next due date.',
      ),
      (
        'Elles sont réservées dans votre budget avant d\'être payées ; une alerte vous prévient quand l\'échéance approche.',
        'They are reserved in your budget before being paid; an alert warns you when the due date is near.',
      ),
      (
        'Quand vous payez, touchez « Marquer comme payée » : la dépense est ajoutée à votre historique et la prochaine échéance est programmée.',
        'When you pay, tap "Mark as paid": the expense is added to your history and the next due date is scheduled.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.savings_outlined,
    title: ('Objectifs d\'épargne', 'Savings goals'),
    summary: (
      'Mettre de l\'argent de côté pour un projet : téléphone, scolarité, fête…',
      'Setting money aside for a project: phone, school fees, celebration…',
    ),
    points: [
      (
        'Plus > Objectifs d\'épargne : un nom, un montant à atteindre et, si vous voulez, une date.',
        'More > Savings goals: a name, a target amount and, if you want, a date.',
      ),
      (
        'beWise calcule l\'effort à fournir par jour, semaine ou mois, et vous prévient si l\'objectif est en retard.',
        'beWise works out the effort needed per day, week or month, and warns you if the goal falls behind.',
      ),
      (
        'L\'argent mis de côté n\'est plus compté dans votre budget : vous ne le dépensez pas par erreur.',
        'Money set aside is no longer counted in your budget: you won\'t spend it by mistake.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.handshake_outlined,
    title: ('Dettes et créances', 'Debts and loans'),
    summary: ('L\'argent que vous devez, et celui qu\'on vous doit.', 'Money you owe, and money owed to you.'),
    points: [
      (
        'Plus > Dettes et créances : ajoutez un emprunt (banque, famille, ami…) ou un prêt que vous avez fait.',
        'More > Debts and loans: add a loan you took (bank, family, friend…) or one you gave.',
      ),
      (
        'Les échéances à rembourser sont réservées dans votre budget ; l\'argent qu\'on vous doit n\'est jamais compté comme disponible tant qu\'il n\'est pas rendu.',
        'Repayments due are reserved in your budget; money owed to you is never counted as available until it is paid back.',
      ),
      (
        '« Stratégies de remboursement » vous propose un ordre de remboursement si vous avez plusieurs dettes.',
        '"Repayment strategies" suggests a repayment order if you have several debts.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.payments_outlined,
    title: ('Mes revenus', 'My income'),
    summary: (
      'Utile surtout si vos revenus varient d\'un mois à l\'autre.',
      'Especially useful if your income changes from month to month.',
    ),
    points: [
      (
        'beWise observe vos entrées d\'argent et calcule un revenu de référence prudent (un mois plutôt faible, pas le meilleur).',
        'beWise looks at the money you receive and works out a careful reference income (a rather low month, not the best one).',
      ),
      (
        'Il vous indique les dépenses essentielles à couvrir en priorité et la réserve de sécurité conseillée.',
        'It shows the essential spending to cover first and the recommended safety cushion.',
      ),
      (
        'Si un objectif d\'épargne est trop ambitieux, il propose une nouvelle date : vous décidez de l\'accepter ou non.',
        'If a savings goal is too ambitious, it suggests a new date: you decide whether to accept it.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.insights_outlined,
    title: ('Prévisions', 'Forecasts'),
    summary: (
      'L\'avenir : combien vous allez dépenser et ce qu\'il vous restera.',
      'The future: how much you will spend and what will be left.',
    ),
    points: [
      (
        'Plus > Prévisions : dépenses estimées pour la semaine et le mois, données sous forme de fourchette (ce sont des estimations).',
        'More > Forecasts: estimated spending for the week and the month, given as a range (these are estimates).',
      ),
      (
        'La courbe montre votre solde sur les 30 prochains jours et vous prévient si vous risquez de manquer d\'argent.',
        'The chart shows your balance over the next 30 days and warns you if you might run short.',
      ),
      (
        'Il faut environ un mois de dépenses enregistrées pour que les prévisions apparaissent.',
        'About a month of recorded spending is needed before forecasts appear.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.query_stats_rounded,
    title: ('Mes habitudes', 'My habits'),
    summary: ('Le passé : où est allé votre argent.', 'The past: where your money went.'),
    points: [
      (
        'Plus > Mes habitudes : vos catégories principales, vos dépenses moyennes par jour, semaine et mois.',
        'More > My habits: your main categories, your average spending per day, week and month.',
      ),
      (
        'beWise repère les dépenses qui reviennent, les petits achats répétés et les hausses inhabituelles.',
        'beWise spots recurring spending, repeated small purchases and unusual increases.',
      ),
      (
        'Il propose des pistes d\'économie, jamais sur l\'essentiel (alimentation, logement, santé, scolarité, transport).',
        'It suggests ways to save, never on essentials (food, housing, health, school, transport).',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.calculate_outlined,
    title: ('Simulateur', 'Simulator'),
    summary: (
      '« Et si j\'achète ? » : tester une décision avant de la prendre.',
      '"What if I buy it?": test a decision before making it.',
    ),
    points: [
      (
        'Plus > Simulateur, onglet « Et si j\'achète ? » : saisissez le prix d\'un achat. beWise montre son effet sur votre budget, maintenant ou plus tard, et les options possibles (attendre, épargner, payer en plusieurs fois).',
        'More > Simulator, "What if I buy?" tab: enter the price of a purchase. beWise shows its effect on your budget, now or later, and the options (wait, save, pay in instalments).',
      ),
      (
        'L\'onglet « Scénario d\'économie » estime ce que vous gagneriez en réduisant une catégorie de dépenses.',
        'The "Savings scenario" tab estimates what you would gain by reducing a spending category.',
      ),
      (
        'Rien n\'est enregistré : c\'est une simulation. Si vous décidez d\'acheter, vous pouvez créer la dépense en un geste.',
        'Nothing is saved: it is a simulation. If you decide to buy, you can create the expense in one tap.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.notifications_outlined,
    title: ('Alertes', 'Alerts'),
    summary: ('beWise vous prévient avant qu\'un problème arrive.', 'beWise warns you before a problem happens.'),
    points: [
      (
        'Budget serré ou épuisé, charge à payer bientôt ou en retard, remboursement à venir ou en retard, objectif à risque, argent qu\'on tarde à vous rendre…',
        'Tight or used-up budget, bill due soon or overdue, repayment due soon or overdue, goal at risk, money owed to you that is late…',
      ),
      (
        'Chaque alerte explique pourquoi elle apparaît et propose une action.',
        'Each alert explains why it appears and suggests an action.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.category_outlined,
    title: ('Catégories', 'Categories'),
    summary: ('Classer vos dépenses pour mieux les comprendre.', 'Sort your spending to understand it better.'),
    points: [
      (
        'Des catégories communes sont proposées (alimentation, transport, logement…).',
        'Common categories are provided (food, transport, housing…).',
      ),
      (
        'Plus > Catégories : créez vos propres catégories, renommez-les ou désactivez celles qui ne vous servent plus (vos anciennes opérations les gardent).',
        'More > Categories: create your own categories, rename them or disable those you no longer use (your past transactions keep them).',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.lock_outline_rounded,
    title: ('Compte et sécurité', 'Account and security'),
    summary: ('Protéger votre compte.', 'Protecting your account.'),
    points: [
      (
        'Plus > Profil et paramètres : votre nom, la langue (français ou anglais), vos revenus.',
        'More > Profile and settings: your name, language (French or English), your income.',
      ),
      (
        'Mot de passe : changez-le avec votre mot de passe actuel, ou avec un code reçu par email si vous l\'avez oublié. Un email vous confirme chaque changement.',
        'Password: change it with your current password, or with a code sent by email if you forgot it. An email confirms every change.',
      ),
      (
        'Mot de passe oublié avant de vous connecter : sur l\'écran de connexion, « Mot de passe oublié ? » vous envoie un code à 6 chiffres, valable 30 minutes.',
        'Forgot your password before signing in: on the sign-in screen, "Forgot password?" sends you a 6-digit code, valid for 30 minutes.',
      ),
      (
        'Double authentification : en plus du mot de passe, un code de votre application d\'authentification (Google Authenticator…) est demandé. Conseillé.',
        'Two-step verification: besides your password, a code from your authenticator app (Google Authenticator…) is required. Recommended.',
      ),
      (
        'Après plusieurs mots de passe incorrects, la connexion est bloquée quelques minutes : c\'est une protection.',
        'After several wrong passwords, sign-in is blocked for a few minutes: it is a protection.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.privacy_tip_outlined,
    title: ('Vos données', 'Your data'),
    summary: ('Vos finances restent privées.', 'Your finances stay private.'),
    points: [
      (
        'Seul vous voyez vos montants. Les administrateurs ne voient que des nombres globaux (combien de comptes, d\'opérations), jamais vos montants.',
        'Only you see your amounts. Administrators only see overall numbers (how many accounts, transactions), never your amounts.',
      ),
      (
        'Un accès de support à votre compte n\'est possible qu\'avec un motif, et il est enregistré.',
        'Support access to your account is only possible with a reason, and it is logged.',
      ),
    ],
  ),
  GuideSection(
    icon: Icons.help_outline_rounded,
    title: ('Questions fréquentes', 'FAQ'),
    summary: ('Les réponses aux questions les plus courantes.', 'Answers to the most common questions.'),
    points: [
      (
        'Mon budget du jour est à 0 : vos charges et échéances à venir dépassent votre solde. Regardez « Comment est-il calculé ? » sur l\'écran Budget.',
        'My daily budget is 0: your upcoming bills and instalments are more than your balance. See "How is it calculated?" on the Budget screen.',
      ),
      (
        'Je n\'ai pas reçu le code par email : regardez dans les courriers indésirables, attendez une minute, puis demandez un nouveau code (3 par heure au maximum).',
        'I didn\'t get the email code: check your spam folder, wait a minute, then ask for a new code (3 per hour at most).',
      ),
      (
        'Les prévisions ne s\'affichent pas : il faut environ un mois de dépenses enregistrées.',
        'Forecasts don\'t show: about a month of recorded spending is needed.',
      ),
      (
        'Je me suis trompé de montant : touchez l\'opération dans Transactions pour la corriger.',
        'I entered the wrong amount: tap the transaction in Transactions to fix it.',
      ),
    ],
  ),
];
