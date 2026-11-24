# Étape 7A : simulateur de décision financière (serveur)

Référence : cahier des charges §5.2 (simulateur), §5.3 (ton non culpabilisant), §5.4 (pas de chiffre sans historique
suffisant), §10 (explicabilité). Le cahier est désormais dans le dépôt : `docs/cahier-des-charges.md`.

## Ce qui est livré
- **Module `simulator`** (`backend/app/modules/simulator/`) : `calculations.py` (fonctions pures), `repository.py`,
  `service.py`, `schemas.py`, `router.py`. **Aucune table, aucune migration** : une simulation n'est jamais enregistrée.
- **`POST /api/v1/simulator/purchase`** : « Et si j'achète ? ».
- **`POST /api/v1/simulator/savings`** : « Et si je réduisais de X % mes dépenses de cette catégorie ? ».
- **Catégories essentielles** (`categories/essentials.py`) : alimentation, logement et loyer, électricité et eau,
  santé, éducation et scolarité, transport, remboursements (liste validée).
- **Réorganisation sans changement de comportement** : le tableau de bord expose `budget_inputs()` (solde, horizon,
  charges, échéances de dettes, sommes réservées) et `average_daily_expense()`. Tableau de bord, alertes et simulateur
  utilisent ces deux fonctions : **un seul calcul**, donc aucune contradiction possible entre les écrans. La fenêtre
  de 30 jours de la dépense moyenne n'est plus définie qu'une fois.

## « Et si j'achète ? »
Exemple de demande :
```json
{"name": "Téléphone", "amount": "120000", "category_id": "…", "essential": false,
 "purchase_date": "2026-11-25", "deferred_date": null,
 "options": [{"kind": "CASH"},
             {"kind": "INSTALLMENTS", "count": 3, "frequency": "MONTHLY", "interest_rate_pct": "12"},
             {"kind": "GOAL", "goal_id": "…"}]}
```
- **Une à trois façons de payer** : comptant, en plusieurs fois (2 à 60 échéances, taux simple facultatif), ou avec
  l'argent d'un objectif (le reste éventuel, comptant).
- **Pour chacune, deux moments** : achat **immédiat** (à `purchase_date`, aujourd'hui par défaut) et achat **différé**
  (à `deferred_date`, par défaut le prochain revenu, ou dans 30 jours s'il est inconnu).
- **Réponse** :
  - `baseline` : le budget du jour SANS l'achat (les mêmes chiffres que l'accueil, un test le vérifie) ;
  - pour chaque option : coût total, intérêts, montant d'une échéance, part prise sur l'objectif et sa progression
    après l'achat ; puis, pour chaque moment, le disponible et le budget par jour après l'achat, le solde prévu à
    l'horizon, ce qui est payé avant et après l'horizon, l'**appréciation** et ses **facteurs**, les **objectifs**
    dont le plan ne tient plus ;
  - `suggestions` et `hypotheses`, sous forme de codes (l'application rédige les textes en FR/EN).

### Règles de calcul
- **Horizon** : le prochain revenu s'il est connu, sinon dans 30 jours, comme le budget du jour.
- **Paiement avant l'horizon** : il pèse sur le budget actuel. `disponible après = disponible − paiements avant
  l'horizon (+ argent de l'objectif utilisé)`. Budget par jour arrondi à l'unité **inférieure** (prudence).
- **Paiement après l'horizon** : il dépend du prochain revenu, dont beWise ne connaît pas le montant. On indique
  combien **mettre de côté par jour** d'ici là pour être prêt (arrondi au-dessus), et ce qu'il resterait alors par jour.
- **Payer avec un objectif ne compte rien deux fois** : le prix baisse le solde, la somme de l'objectif cesse d'être
  réservée ; l'effet net sur le disponible est `−(prix − part de l'objectif)`. La simulation ne retire rien de
  l'objectif : c'est l'utilisateur qui le fera s'il décide d'acheter.
- **Objectifs touchés** : pour chaque objectif actif avec échéance, la part à mettre de côté avant l'horizon vaut
  `reste × jours jusqu'à l'horizon / jours avant l'échéance` (arrondi au-dessus). Les objectifs sont servis par ordre
  de priorité ; on signale ceux qui « tenaient » avant l'achat et plus après.
- **En plusieurs fois** : première échéance le jour de l'achat, intérêt simple annuel, parts égales arrondies au-dessus
  (même calcul que les dettes de l'étape 6).

### Appréciations
| Appréciation | Quand |
|---|---|
| `COMFORTABLE` | rien d'inquiétant |
| `TIGHT` | le budget par jour passe sous la moitié de la dépense quotidienne moyenne (même seuil que l'alerte « Budget serré »), ou le plan d'un objectif ne tient plus, ou préparer un paiement futur rendrait le budget serré |
| `DIFFICULT` | le disponible devient négatif : des charges ou des échéances ne seraient plus couvertes |
| `TO_PLAN` | même situation pour un achat **essentiel** : jamais « déconseillé », il faut l'organiser (cahier §5.3) |
| `IMPOSSIBLE` | le premier paiement de la période dépasse le solde |

L'achat est **essentiel** si l'utilisateur le dit, sinon si sa catégorie est essentielle.

### Suggestions (seulement si aucune option n'est confortable tout de suite)
- `DEFER` : différer, si l'achat différé est mieux apprécié (avec la date) ;
- `SPREAD` : le plus petit nombre d'échéances mensuelles **sans intérêt** (2, 3, 4, 6, 10 ou 12) qui rend l'achat
  confortable, avec le montant de chaque échéance (hypothèse `SPREAD_NEEDS_SELLER` : le vendeur doit l'accepter) ;
- `USE_GOAL` : un objectif actif dont la somme mise de côté suffit ;
- `CREATE_GOAL` : créer un objectif, avec l'effort par semaine et par mois pour l'atteindre à la date différée (ou dans
  3 mois si elle est trop proche).

### Hypothèses renvoyées
`BALANCE_FROM_RECORDS`, `HORIZON_NEXT_INCOME` ou `HORIZON_30_DAYS`, `COMMITMENTS_INCLUDED`, `AVERAGE_DAILY_EXPENSE`,
et selon le cas `RESERVED_KEPT`, `EXPECTED_INCOME_NOT_COUNTED`, `SIMPLE_INTEREST`, `NEXT_INCOME_UNKNOWN`,
`SPREAD_NEEDS_SELLER`.

## « Scénario d'économie »
`{"category_id": "…", "reduction_pct": 15, "purchase_amount": "45000"}` (pourcentage de 1 à 90).
- **Moyenne mensuelle de la catégorie** : dépenses confirmées sur une fenêtre de 90 jours, raccourcie à l'historique
  réel de l'utilisateur (pour ne pas diluer la moyenne avec des jours sans beWise), ramenées à 30 jours.
- **Économie estimée** : moyenne × pourcentage, arrondie à l'unité **inférieure** (estimation prudente).
- **En combien de mois** chaque objectif actif serait atteint, et l'achat payé, si l'économie était mise de côté.
- **Moins de 30 jours d'historique** : aucun chiffre (`sufficient_history: false`, hypothèse `HISTORY_TOO_SHORT`).
- `essential: true` pour une catégorie essentielle : l'application rappellera que réduire peut être difficile.

## Validation et sécurité
Montants positifs ; dates d'achat entre aujourd'hui et 2 ans ; `as_of` à un jour près, comme le tableau de bord ;
catégorie de dépense commune ou à l'utilisateur ; objectif actif et à l'utilisateur ; trois options au plus ; champs
qui ne s'appliquent pas à une façon de payer refusés ; `extra="forbid"` partout.

## Vérifier
1. `cd backend && pytest -v` : **269 tests** (30 nouveaux : `test_simulator_calculations.py`, `test_simulator.py`).
   Aucune migration à appliquer.
2. `docker compose up --build -d`, puis dans `/docs` : `POST /simulator/purchase` avec l'exemple ci-dessus (sans
   `category_id` ni `goal_id`), et `POST /simulator/savings` avec l'identifiant de la catégorie Alimentation.

Vérifications faites pendant le développement : tests sous Python 3.12 (version de l'image Docker) et 3.13 ; parcours
complet rejoué sur PostgreSQL 16 (`alembic check` : aucun écart, le simulateur ne crée aucune table).
