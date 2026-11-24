# Étape 7B : simulateur de décision financière (mobile)

## Ce qui est livré
**Plus > Simulateur** remplace l'écran « Bientôt ». Il a deux onglets, qui gardent leur saisie quand on passe de l'un à
l'autre.

### « Et si j'achète ? »
- **Saisie** : nom, montant, catégorie (facultative), date de l'achat (aujourd'hui par défaut), date de l'achat différé
  (« après votre prochain revenu » par défaut, modifiable), essentiel ou facultatif (sans choix : beWise se fie à la
  catégorie), et **une à trois façons de payer** : comptant, en plusieurs fois (nombre d'échéances, chaque mois ou
  chaque semaine, taux facultatif), avec l'argent d'un objectif (liste des objectifs actifs).
- **Résultat**, affiché sous le formulaire :
  - **Sans cet achat** : budget par jour jusqu'au prochain revenu, disponible, solde prévu ;
  - **une carte par façon de payer** : coût total, intérêts, montant des échéances, part prise sur l'objectif ; puis
    **Maintenant** et **Le (date différée)**, chacun avec son appréciation en couleur (Confortable, Serré, Difficile,
    À prévoir, Impossible), une phrase d'explication, ce qu'il resterait par jour, le disponible après, ce qu'il
    faudrait mettre de côté par jour pour un paiement qui tombe après le prochain revenu, les objectifs qui ne
    tiendraient plus, et un « Pourquoi ? » dépliable avec les chiffres ;
  - **Pistes à envisager** (si rien n'est confortable) : attendre, payer en plusieurs fois, utiliser un objectif,
    créer un objectif avec l'effort par semaine et par mois ;
  - **Hypothèses du calcul** (dépliables) et le rappel « la décision vous appartient ».
- **Passer à l'action**, toujours avec un formulaire **pré-rempli que l'utilisateur relit et valide** (rien n'est
  enregistré automatiquement) : « Enregistrer la dépense » (montant, description, catégorie), « Créer un objectif »
  (nom, montant, date proposée), « Enregistrer comme dette » si une option en plusieurs fois a été simulée (montant,
  nombre d'échéances, fréquence, taux, première échéance).

### « Scénario d'économie »
Catégorie de dépenses, pourcentage de réduction (curseur de 5 à 50 %), montant d'un achat à financer (facultatif).
Le résultat donne la dépense mensuelle moyenne de la catégorie, l'économie estimée par mois, le nombre de mois pour
chaque objectif et pour l'achat. Pour une catégorie essentielle, un encadré rappelle que réduire peut être difficile
et qu'il ne faut pas se priver de l'essentiel. Avec moins d'un mois d'historique, aucun chiffre n'est affiché, juste
l'explication.

## Décisions importantes
- **Le mobile n'invente aucun chiffre** : il envoie la demande, le serveur calcule tout (étape 7A), l'application met en
  forme. Les montants restent du texte ; les phrases sont composées en FR/EN à partir des codes reçus.
- **Ton non culpabilisant** (cahier §5.3) : un achat essentiel est « À prévoir », jamais « Difficile » ; les pistes
  sont des propositions ; chaque résultat rappelle qu'il s'agit d'estimations.
- **Formulaires pré-remplis** : `TransactionDraft`, `GoalDraft` et de nouveaux champs de `DebtFormArgs` permettent
  d'ouvrir les formulaires existants avec des valeurs proposées. Les mêmes règles de validation s'appliquent, et la
  même clé d'idempotence protège contre les doublons.
- **`PurchaseSimulation`** et non `Simulation` : Flutter possède déjà une classe `Simulation` (animations physiques),
  et le même nom aurait été ambigu.
- **Carte d'option en `Material`** : les « Pourquoi ? » dépliables y dessinent leur effet de toucher (Flutter le
  signale sinon).
- **Pastilles « Bientôt »** : le Simulateur n'en a plus. Les deux tests qui les comptent ont été mis à jour (il ne
  reste que Portefeuilles, plus Administration pour un ADMIN), comme à l'étape 5C.

## Fichiers
`lib/features/simulator/` : `data/simulation.dart`, `data/simulator_api.dart`, `presentation/simulator_screen.dart`,
`purchase_tab.dart`, `purchase_result.dart`, `savings_tab.dart`. Modifiés : routeur (écran du simulateur ; `extra`
pré-rempli pour `/transactions/new` et `/goals/new`), menu Plus, formulaires de dépense, d'objectif et de dette,
`AppStrings`, `FieldKeys`. Tests : `test/simulator_test.dart`, `FakeSimulatorApi` dans `test/helpers/fakes.dart`.

## Vérifier
1. Backend de l'étape 7A lancé (aucune migration).
2. `cd mobile && flutter pub get && flutter analyze && flutter test` : aucune erreur d'analyse, **123 tests** passent
   (9 nouveaux).
3. Sur le téléphone, Plus > Simulateur :
   - « Téléphone », 30 000, comptant : comparez Maintenant et la date différée, ouvrez « Pourquoi ? » et les
     hypothèses ;
   - un montant proche de votre disponible : des pistes apparaissent ; « Créer un objectif » ouvre le formulaire
     pré-rempli ;
   - ajoutez « En plusieurs fois » (4 échéances, 12 %) : coût total et intérêts ; « Enregistrer comme dette » ;
   - onglet « Scénario d'économie », Alimentation, 15 % : estimation, ou message d'historique insuffisant.

Vérification faite pendant le développement : le simulateur a été rendu à la taille d'un téléphone (360 × 740), avec
trois façons de payer, des noms et montants très longs : aucun débordement.
