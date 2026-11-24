# Étape 9 : analyse des habitudes (serveur + mobile)

Référence : cahier des charges §5.3 (analyse des comportements, recommandations non culpabilisantes) et §4.2
(dépenses récurrentes et petites dépenses répétées).

## Ce qui est livré
- **Serveur** : module `analysis` et route **`GET /api/v1/analysis?as_of=`** (aucune table, aucune migration).
- **Mobile** : **Plus > Mes habitudes**, et un bouton « Analyser mes habitudes » en bas de l'onglet Prévisions.

| Section | Contenu |
|---|---|
| En moyenne | dépense par jour, par semaine, par mois (cahier §5.3) |
| Où va votre argent | les 5 premières catégories, leur part et leur montant mensuel ; chacune est marquée essentielle ou non |
| Évolution sur 3 mois | revenus et dépenses de chaque bloc de 30 jours, variation du dernier par rapport au précédent |
| Dépenses qui reviennent | dépenses de même description, même catégorie, montant à ±15 %, environ chaque semaine ou chaque mois, et pas encore déclarées comme charges ; bouton **« Déclarer comme charge »** qui ouvre le formulaire pré-rempli (nom, montant, fréquence, catégorie, prochaine date) |
| Petits achats répétés | au moins 6 par mois dans une catégorie, chacun dans le quart le moins cher de vos dépenses (« petit » dépend de chacun) |
| Dépenses inhabituelles | sur les 30 derniers jours, au moins 3 fois le montant habituel (médiane) de leur catégorie, avec le rappel qu'un gros achat ponctuel est souvent normal |
| Pistes d'économie | catégories **non essentielles** d'au moins 5 % des dépenses courantes : « réduire de 10 % ≈ X par mois », estimation arrondie vers le bas |
| Hypothèses et limites | fenêtre d'observation, catégories essentielles protégées, estimations non garanties, seuil des « petits » achats |

Les catégories en hausse calculées pour les prévisions (étape 8A) sont aussi renvoyées par `/analysis`.

## Décisions (cahier §5.3)
- **Ton non culpabilisant** : l'écran annonce « des constats pour vous aider à décider, pas des reproches ». Une dépense
  inhabituelle est « à vérifier », pas « excessive ».
- **Les dépenses essentielles sont protégées** : alimentation, logement et loyer, électricité et eau, santé,
  éducation et scolarité, transport, remboursements (liste de l'étape 7) ne reçoivent jamais de piste d'économie. Les
  charges récurrentes déclarées non plus (on ne réduit pas un loyer de 10 %).
- **Rien sans historique** : moins de 30 jours, une explication et aucun chiffre ; les hausses par catégorie demandent
  60 jours.
- **Détection prudente des dépenses qui reviennent** : il faut une description identique (après normalisation : sans
  accents, majuscules ni ponctuation) et au moins deux écarts sur trois réellement réguliers. La médiane seule ne
  suffit pas : un test a montré que des écarts de 2 et 15 jours passaient pour « hebdomadaires ». Sans description,
  beWise ne devine pas.
- **Arrondis cohérents** : l'économie estimée se calcule sur le montant mensuel affiché (10 000 par mois donne bien
  1 000, et non 999). Défaut trouvé par un test, corrigé.
- **Formulaire de charge pré-rempli** (`ChargeDraft`) : rien n'est enregistré tant que l'utilisateur ne valide pas.
- **Petits écrans** : la ligne « dépense qui revient + bouton » débordait à 360 dp ; le bouton passe désormais sous le
  texte. Vérifié à 320 et 360 dp.

## Vérifier
1. `cd backend && pytest -v` : **299 tests** (12 nouveaux : `test_analysis_calculations.py`, `test_analysis.py`).
2. `cd mobile && flutter analyze && flutter test` : aucune erreur, **138 tests** (6 nouveaux : `test/analysis_test.dart`).
3. Sur le téléphone, avec au moins un mois de dépenses : Plus > Mes habitudes. Saisissez trois semaines de suite une
   dépense « Taxi moto » d'environ le même montant : elle apparaît dans « Dépenses qui reviennent », et « Déclarer comme
   charge » ouvre le formulaire pré-rempli.
