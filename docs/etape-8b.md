# Étape 8B : prévisions (mobile)

## Ce qui est livré
- **Nouvel onglet « Prévisions »** dans la barre du bas (5 onglets : Accueil, Transactions, Budget, Prévisions, Plus),
  ajouté comme prévu à l'étape 4B : une valeur dans `AppTab`, sa branche dans le routeur.
- **Écran Prévisions** :
  - un rappel que ce sont des estimations, distinctes des opérations réelles, et le badge d'**incertitude** (faible,
    moyenne, forte) avec son explication (nombre de jours observés, régularité des dépenses) ;
  - le **graphique du solde des 30 prochains jours**, dessiné avec Flutter (aucune bibliothèque) : bande = fourchette,
    trait plein = estimation, tirets = « si vos entrées attendues arrivent », ligne rouge = zéro quand la courbe s'en
    approche ; puis le point le plus bas, le risque de passer sous zéro avec sa date, et un rappel quand le prochain
    revenu n'est pas compté faute de montant ;
  - **les 7 prochains jours** et **ce mois-ci** : une fourchette (« entre … et … »), la valeur centrale, et le détail
    (déjà sorti, charges et échéances prévues, dépenses courantes estimées) ;
  - **catégories en hausse** (ou nouvelles), avec leur évolution en % ;
  - **capacité d'épargne probable** : fourchette mensuelle, détail revenus − dépenses − remboursements, comparaison
    avec l'effort demandé par les objectifs. Si elle est négative, le message suggère sans culpabiliser
    (cahier §5.3) ;
  - **hypothèses et limites**, en FR et en EN.
- **Sans un mois d'historique** : une seule explication, aucun chiffre (cahier §5.4).
- **Accueil** : carte « Prévision (estimation) » sous le tableau de bord (sorties du mois en fourchette, point le plus
  bas ou risque) ; elle mène à l'onglet. Elle n'apparaît pas tant que l'historique est insuffisant.
- **Rechargement** : toute action sur l'argent (opération, charge, objectif, dette) recharge aussi les prévisions.

## Nettoyage
Deux anciens fichiers qui n'étaient importés nulle part ont été supprimés (vérifié, y compris les imports relatifs) :
`lib/core/network/token_storage.dart` (ancienne version de `core/storage/token_storage.dart`) et
`lib/features/shell/presentation/app_shell.dart` (ancienne version de `core/navigation/main_shell.dart`).

## Décisions
- **Le mobile ne calcule rien** : les montants restent du texte ; le graphique les convertit en nombres seulement pour
  placer les points.
- **Petits écrans** : à 320 et 360 dp de large, deux lignes débordaient (dates sous le graphique, légende longue).
  Elles passent maintenant à la ligne ou sont abrégées. Vérifié par un rendu à ces tailles.
- **Tests** : `FakeForecastsApi` répond par défaut « historique insuffisant », pour que l'accueil des autres tests ne
  change pas ; le test de la barre du bas connaît le 5e onglet.

## Vérifier
1. Backend de l'étape 8A lancé (aucune migration).
2. `cd mobile && flutter pub get && flutter analyze && flutter test` : aucune erreur d'analyse, **132 tests** (9 nouveaux).
3. Sur le téléphone : avec moins d'un mois de dépenses, l'onglet Prévisions explique qu'il manque de l'historique.
   Avec plus d'un mois : le graphique, les fourchettes et les hypothèses s'affichent. Enregistrez un revenu ATTENDU
   dans les 30 jours : la courbe en tirets apparaît, la courbe principale ne bouge pas.
