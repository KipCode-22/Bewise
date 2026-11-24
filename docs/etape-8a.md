# Étape 8A : prévisions (serveur)

Référence : cahier des charges §5.4 (prévisions, période, hypothèses, incertitude, historique insuffisant), §6
(prévisions distinguées des opérations réelles), §10 (méthodes statistiques quand l'historique suffit).

## Ce qui est livré
- **Module `forecasts`** (`backend/app/modules/forecasts/`) : `calculations.py` (fonctions pures), `repository.py`,
  `service.py`, `schemas.py`, `router.py`. **Aucune table, aucune migration** : les prévisions sont recalculées à chaque
  demande.
- **`GET /api/v1/forecasts?as_of=AAAA-MM-JJ`** : une seule réponse avec tout ce qu'il faut à l'onglet Prévisions.
- **`docs/feuille-de-route.md`** : toutes les exigences du cahier et leur statut, mis à jour à chaque étape.

## Ce que contient la réponse
| Champ | Contenu |
|---|---|
| `sufficient_history`, `history_days`, `window_days` | historique disponible et fenêtre d'observation (90 jours au plus) |
| `uncertainty`, `variability_pct` | incertitude `LOW` / `MEDIUM` / `HIGH` et écart des semaines en % de leur moyenne |
| `daily_average` | dépense **courante** moyenne par jour |
| `week` | les 7 prochains jours : dépenses courantes estimées (basse / centrale / haute) + charges et échéances prévues |
| `month` | le mois en cours : déjà sorti (dépenses + remboursements de dettes) + reste estimé + prévu |
| `balance` | le solde des 30 prochains jours, jour par jour (basse / centrale / haute + `with_expected`), le point le plus bas, le risque de passer sous zéro (`NONE`, `POSSIBLE`, `LIKELY`) et sa date |
| `rising_categories` | catégories dont les dépenses courantes augmentent (ou qui apparaissent) |
| `savings_capacity` | ce qui reste habituellement chaque mois (revenus reçus − dépenses − remboursements de dettes), avec sa fourchette, comparé à l'effort mensuel demandé par les objectifs |
| `hypotheses` | les hypothèses et limites, en codes (l'application rédige les textes en FR/EN) |

## Méthode (explicable, sans boîte noire)
- **Dépenses courantes** : dépenses confirmées qui ne viennent pas d'une charge récurrente. Moyenne par jour sur la
  fenêtre (90 jours, ou l'historique réel s'il est plus court, pour ne pas diluer la moyenne).
- **Ce qui est déjà connu n'est pas estimé** : chaque échéance de charge récurrente active et chaque échéance non
  couverte d'une dette est placée **à sa date**. Une échéance en retard est placée demain (elle reste à régler) ; une
  charge en retard compte une fois, comme dans le budget du jour.
- **Fourchette** : écart type des totaux des semaines complètes observées, ramené à la période :
  `écart × √(jours / 7)`. Exemple : semaines alternant 10 000 et 20 000 → 2 000 par jour, et pour 7 jours une
  fourchette de 8 777 à 19 223 autour de 14 000 (vérifié dans les tests).
- **Incertitude** : `HIGH` si l'historique fait moins de 60 jours, ou si l'écart des semaines dépasse 60 % de leur
  moyenne ; `MEDIUM` au-delà de 30 % ; `LOW` sinon.
- **Moins de 30 jours d'historique** : aucun chiffre (`sufficient_history: false`, hypothèse `HISTORY_TOO_SHORT`).
- **Courbe prudente** : aucun revenu attendu dans la courbe principale (cahier §11). `with_expected` montre ce que
  deviendrait le solde si les revenus attendus et les remboursements qu'on vous doit arrivaient. Si la date du
  prochain revenu est connue mais pas son montant, l'hypothèse `NEXT_INCOME_AMOUNT_UNKNOWN` le signale : la courbe
  baisse jusqu'à ce que le revenu soit enregistré.
- **Risque** : `LIKELY` si l'estimation centrale passe sous zéro, `POSSIBLE` si seule la fourchette basse y passe.
- **Catégories en hausse** : 30 derniers jours comparés aux 60 précédents (ramenés à 30 jours), à partir de 60 jours
  d'historique ; hausse d'au moins 25 % et part d'au moins 5 % des dépenses courantes récentes. Une catégorie sans
  dépense avant est signalée comme nouvelle.
- **Capacité d'épargne** : moyenne des blocs de 30 jours observés (3 au plus) ; la fourchette va du plus mauvais au
  meilleur mois. Un emprunt reçu n'est pas un revenu et l'argent rendu par quelqu'un non plus : ils n'y entrent pas.
- **Arrondis** : estimations à l'unité ; borne basse vers le bas, borne haute vers le haut.
- **Pas de Pandas ni de NumPy** (décision validée) : des calculs simples en Python standard, avec des montants exacts
  (`Decimal`). On les ajoutera quand l'historique permettra de vrais modèles de séries temporelles.

## Hypothèses renvoyées
`WINDOW_DAYS`, `UNCERTAINTY`, `VARIABLE_ESTIMATED`, `SCHEDULED_AT_DATE`, `NO_EXPECTED_INCOME_IN_MAIN_CURVE`,
`DEBT_PAYMENTS_INCLUDED`, et selon le cas `EXPECTED_INFLOWS`, `NEXT_INCOME_AMOUNT_UNKNOWN`, `SAVINGS_ONE_MONTH`,
`HISTORY_TOO_SHORT`.

## Vérifier
1. `cd backend && pytest -v` : **287 tests** (18 nouveaux : `test_forecasts_calculations.py`, `test_forecasts.py`).
   Aucune migration.
2. Dans `/docs` : `GET /forecasts` avec un compte qui a au moins un mois de dépenses.

Vérifications faites pendant le développement : tests sous Python 3.12 et 3.13 ; parcours rejoué sur PostgreSQL 16.
