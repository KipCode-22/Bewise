# Étape 6B : dettes et créances (mobile)

## Ce qui est livré
- **Plus > Dettes et créances** : deux onglets, « À rembourser » et « À recevoir ». Chaque côté affiche son total
  (et ce qui est en retard), les dettes en cours, puis les soldées. Le bouton « Nouvelle dette » / « Nouveau prêt » suit
  l'onglet affiché.
- **Détail** : reste à rembourser (ou à recevoir), progression, dates, taux, intérêts prévus et payés, retard,
  **échéancier** avec l'état de chaque échéance (payée, en partie payée, à venir, en retard), **historique** des
  remboursements (capital et intérêts) avec « Annuler ce remboursement ». Menu : modifier, supprimer.
- **Formulaire** (création et modification) : sens (je dois / on me doit), nom et type de la contrepartie (particulier,
  banque, microfinance, autre), montant, date, taux annuel facultatif, mode de remboursement (en une fois, par
  échéances, souple). Par échéances : **échéances égales** (nombre, chaque mois ou chaque semaine, première échéance,
  montant annoncé par le prêteur facultatif) ou **saisies à la main** (date + montant, ligne par ligne). Interrupteur
  « Déjà en partie remboursé avant aujourd'hui » avec le capital déjà remboursé.
- **Feuille de remboursement** : capital, intérêts (facultatif), date, note.
- **Stratégies de remboursement** (icône en haut de la liste) : avalanche et boule de neige, d'abord l'ordre conseillé,
  puis la simulation pour le budget mensuel saisi (durée, intérêts, mois où chaque dette est soldée, la moins chère et
  l'économie réalisée).
- **Question « Avez-vous des emprunts en cours ? »** à la première utilisation, juste après l'onboarding, et aussi pour
  les comptes créés avant l'étape 6.
- **Accueil** : carte « Dettes et créances » (à rembourser, dont en retard ou prochaine échéance ; à recevoir), affichée
  seulement s'il y a au moins une dette ou une créance en cours. La carte du budget du jour indique « Échéances de dettes
  déduites ».
- **Onglet Budget** : ligne « Échéances de dettes » dans le détail du calcul, formule mise à jour, bouton « Gérer mes
  dettes ».
- **Alertes** : textes FR/EN des quatre nouvelles alertes ; « Voir » ouvre la dette concernée ; dans « Pourquoi cette
  alerte ? », le facteur `remaining` s'intitule « Reste à rembourser » ou « Reste à recevoir » (et non « Reste à
  épargner »).

## Décisions importantes
- **Le mobile ne calcule aucun montant.** Reste à payer, statut, retard, état des échéances, totaux de chaque côté :
  tout vient du serveur (la liste lit les totaux dans la synthèse du tableau de bord). Les montants restent du texte ;
  seuls les validateurs de saisie les comparent, comme aide (le serveur revérifie tout).
- **Clé d'idempotence générée à l'ouverture** du formulaire de création et de la feuille de remboursement, réutilisée à
  chaque nouvel essai : un appui après une coupure réseau ne crée ni une seconde dette ni un second remboursement. Un test
  le vérifie (première tentative en échec réseau, seconde réussie, même clé).
- **Modification = seulement ce qui a changé.** Les champs simples partent en PATCH (`null` efface le taux ou la note).
  Le mode et l'échéancier ne sont renvoyés (PUT `/debts/{id}/schedule`) que si l'utilisateur y a touché ; l'écran
  prévient alors que les remboursements déjà faits seront répartis sur le nouvel échéancier.
- **Question des emprunts : un écran à part, pas une 4e étape de l'onboarding.** Le routeur l'affiche tant que
  `debts_question_answered` est faux. Ainsi les comptes existants la voient aussi, sans être renvoyés à l'onboarding.
  « Non » enregistre la réponse ; « Oui » ouvre le formulaire (seule route permise tant que la question n'a pas de
  réponse) et l'enregistrement de la dette y répond. Revenir du formulaire sans enregistrer repose la question. Un
  serveur plus ancien, qui ne renvoie pas le champ, ne déclenche pas la question.
- **Retour à l'accueil après « Oui »** : répondre change le profil et le routeur reconstruit sa pile. L'écran de la
  question n'existe alors plus, donc le formulaire va à l'accueil au lieu de revenir en arrière. Ce problème a été
  trouvé par un test.
- **Explications là où l'utilisateur agit** : chaque détail rappelle qu'un remboursement n'est ni une dépense ni un
  revenu. Un emprunt antérieur au solde de départ est signalé comme déjà compris dedans. Si une charge récurrente
  « Remboursements » existe, une carte « Attention au double comptage » propose d'aller la supprimer. L'argent à
  recevoir est toujours accompagné de la mention « pas compté dans votre budget ».
- **Conventions respectées** : textes FR et EN dans `AppStrings` (vérifiés sans doublon de nom), tag de bouton flottant
  `HeroTags.debts`, clés de champs dans `FieldKeys`, réutilisation de `AppTextField`, `PickerField`, `PrimaryButton`,
  `ErrorBanner`, `confirmDialog`, `GoalProgressBar`, design existant (cartes arrondies, vert profond / jaune soleil).

## Fichiers
`lib/features/debts/` : `data/debt.dart`, `data/debts_api.dart`, `application/debts_providers.dart`,
`presentation/` (`debts_screen`, `debt_detail_screen`, `debt_form_screen`, `debt_payment_sheet`, `debt_strategy_screen`,
`debts_question_screen`, `debts_summary_card`, `debt_widgets`). Modifiés : routeur (routes `/more/debts`,
`/more/debts/strategy`, `/more/debts/:id`, `/debts/new`, `/debts/edit`, `/debts-question` et la redirection de la
question), menu Plus, accueil (section du tableau de bord), onglet Budget, alertes, modèles `Profile`, `Balance`,
`BudgetEstimate`, `Dashboard`, `AppStrings`, `HeroTags`, `FieldKeys`. Tests : `test/debts_test.dart`, faux
`FakeDebtsApi` dans `test/helpers/fakes.dart`.

## Vérifier
1. Backend à jour (étape 6A, migration `0008` appliquée).
2. `cd mobile && flutter pub get && flutter analyze && flutter test` : aucune erreur d'analyse, **114 tests** passent
   (24 nouveaux).
3. Sur le téléphone :
   - Un compte existant voit d'abord « Avez-vous des emprunts en cours ? ». « Non » mène à l'accueil et la question ne
     revient plus.
   - Plus > Dettes et créances > Nouvelle dette : « Crédit du Sahel », Microfinance, 300 000, taux 24, Par échéances,
     6 échéances égales. Le détail montre l'échéancier ; la carte de l'accueil montre « À rembourser » ; l'onglet Budget
     montre les échéances déduites si la première tombe avant votre prochain revenu.
   - « Enregistrer un remboursement » : 50 000 de capital et 6 000 d'intérêts. Le reste baisse de 50 000, le solde de
     56 000, et aucune opération n'apparaît dans Transactions.
   - Onglet « À recevoir » > Nouveau prêt : l'argent prêté baisse le solde mais n'est jamais compté comme disponible.
   - L'icône des stratégies, avec 30 000 par mois : comparaison avalanche / boule de neige.

Vérification faite pendant le développement : tous les nouveaux écrans ont été rendus à la taille d'un téléphone
(360 × 740), avec des noms et des montants très longs, sans aucun débordement.
