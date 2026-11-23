# Étape 6A : dettes et créances (serveur)

## Ce qui est livré
- **Module `debts`** (`backend/app/modules/debts/`) : `models.py`, `schemas.py`, `calculations.py` (fonctions pures),
  `repository.py`, `service.py`, `router.py`. Migration `0008` (tables `debts`, `debt_installments`, `debt_payments`
  et colonne `user_profiles.debts_declared_at`).
- **Intégrations** : solde (`/transactions/balance`), budget du jour et synthèse du tableau de bord (`/dashboard`),
  quatre nouvelles alertes (`/alerts`), question « Avez-vous des emprunts en cours ? » sur le profil.
- **Nettoyage** : deux fichiers mobiles orphelins supprimés (`lib/shared/widgets/coming_soon_screen.dart`, qui faisait
  échouer `flutter analyze`, et `lib/core/l10n/strings.dart`, ancienne classe `Strings` remplacée par `AppStrings`),
  ainsi que `stringsProvider` dans `lib/core/l10n/language_provider.dart`, seul utilisateur de `Strings` et utilisé
  nulle part. Résultat : `flutter analyze` ne signale plus aucune erreur, `flutter test` passe toujours (90 tests).

## Routes (sous /api/v1, utilisateur connecté)
| Route | Rôle |
|---|---|
| `GET /debts?direction=OWED\|LENT&include_settled=` | liste : en retard d'abord, puis prochaine échéance ; soldées en dernier |
| `POST /debts` | crée une dette (OWED) ou une créance (LENT), avec son échéancier (en-tête `Idempotency-Key`) |
| `GET /debts/{id}` | détail : échéancier avec l'état de chaque échéance, historique des remboursements |
| `PATCH /debts/{id}` | correction partielle (`null` efface le taux, la note, la date limite d'un remboursement souple) |
| `PUT /debts/{id}/schedule` | change le mode de remboursement et/ou l'échéancier |
| `DELETE /debts/{id}` | suppression logique |
| `POST /debts/{id}/payments` | enregistre un remboursement, capital et intérêts séparés (en-tête `Idempotency-Key`) |
| `DELETE /debts/{id}/payments/{pid}` | annule un remboursement saisi par erreur |
| `GET /debts/summary` | à rembourser / à recevoir (aussi inclus dans `GET /dashboard`, champ `debts`) |
| `GET /debts/strategy?monthly_budget=` | compare avalanche et boule de neige |

Exemple de création avec échéancier généré :
```json
{"direction": "OWED", "counterparty": "Crédit du Sahel", "counterparty_type": "MICROFINANCE",
 "principal": "300000", "borrowed_on": "2026-11-01", "interest_rate_pct": "24",
 "repayment_mode": "INSTALLMENTS",
 "schedule": {"generate": {"count": 6, "frequency": "MONTHLY", "first_due_date": "2026-12-01"}}}
```
Échéancier saisi à la main : `"schedule": {"installments": [{"due_date": "2026-12-01", "amount": "60000"}, ...]}`.
Montant annoncé par le prêteur : ajouter `"installment_amount": "55000"` dans `generate`.

## Décisions importantes
- **Un emprunt n'est pas un revenu, un remboursement n'est pas une dépense.** Enregistrer un remboursement ne crée
  **aucune** opération. Le solde intègre un **flux net des dettes** :
  `solde = solde de départ + revenus confirmés − dépenses + emprunté − prêté − remboursements versés + remboursements reçus`.
  Le champ `debt_flow` de `/transactions/balance` le montre. Les totaux du mois, les dépenses par catégorie et la
  dépense quotidienne moyenne (utilisée par l'alerte « budget serré ») n'en sont donc pas faussés.
- **Capital et intérêts séparés.** Seul le capital réduit le « reste à rembourser ». Les intérêts payés baissent le
  solde (c'est de l'argent sorti) mais sont suivis à part : `interest_paid` par dette, `interest_month` dans la synthèse.
- **Rien n'est stocké qui puisse se contredire** : reste à payer, statut (`ACTIVE`, `OVERDUE`, `SETTLED`), retard et
  état de chaque échéance (`PAID`, `PARTIAL`, `PENDING`, `LATE`) sont recalculés à partir des remboursements.
- **Imputation à l'échéance la plus ancienne d'abord** : un remboursement (capital + intérêts) couvre les échéances
  dans l'ordre. Une dette dont le capital est entièrement remboursé est **soldée**, même si des intérêts prévus n'ont
  pas été payés (le prêteur a pu y renoncer).
- **Trois modes** : en une fois (`LUMP_SUM`, date limite obligatoire), par échéances (`INSTALLMENTS`, échéancier
  obligatoire ; la date limite est celle de la dernière échéance), souple (`FLEXIBLE`, date limite facultative). En une
  fois et souple avec date limite, l'échéance unique se déduit du capital, du taux et de la date : elle n'est pas stockée.
- **Intérêts simples annuels** : `capital × taux / 100 × jours / 365`. C'est une estimation simple à expliquer. Les
  échéances générées sont arrondies à l'unité **supérieure** (une dette s'estime par prudence vers le haut) et la
  dernière absorbe l'écart : la somme vaut exactement le total. Un échéancier doit couvrir au moins le capital restant.
- **Date du solde de départ (question 1, validée)** : comme pour les opérations, un emprunt ou un prêt ne modifie le
  solde que s'il est daté du jour du solde de départ ou après. Un emprunt plus ancien est déjà dans le solde déclaré :
  seuls ses remboursements suivants comptent. Le champ `counted_in_balance` l'indique.
- **Emprunts déjà en cours à la première utilisation** : le profil porte `debts_question_answered`
  (`PATCH /profile/me` avec `{"debts_question_answered": true}` après un « non » ; saisir une dette y répond aussi).
  La question ne fait **pas** partie de `onboarding_completed` : les comptes existants ne sont pas renvoyés à
  l'onboarding, l'application la posera à part (étape 6B). Pour un emprunt en cours, `repaid_before_tracking` indique
  le capital déjà remboursé avant le suivi ; il ne touche jamais le solde. Il est refusé pour un emprunt daté d'après le
  solde de départ : ses remboursements doivent alors être saisis un par un, sinon le solde serait faux.
- **Budget du jour** : `disponible = solde − charges dues − échéances de dettes dues − sommes réservées`, jusqu'au
  prochain revenu (ou 30 jours). Contrairement à une charge récurrente (une échéance manquée compte une fois), **chaque**
  échéance de dette en retard est comptée : ce sont des montants distincts réellement dus. Les **créances ne sont jamais
  comptées** comme de l'argent disponible, comme un revenu attendu.
- **Double comptage avec les charges récurrentes (question 2, validée)** : on avertit, on ne décide pas à la place de
  l'utilisateur. Le détail d'une dette liste dans `similar_charges` les charges récurrentes actives de la catégorie
  « Remboursements » ; l'application proposera de les supprimer.
- **Alertes** (calculées, jamais stockées ; seuil `DEBT_DUE_SOON_DAYS = 7` en tête de `alerts/calculations.py`) :

  | Alerte | Se déclenche quand | Gravité |
  |---|---|---|
  | `DEBT_OVERDUE` | une échéance de dette est dépassée et pas couverte | haute |
  | `DEBT_DUE_SOON` | la prochaine échéance tombe dans les 7 jours | moyenne |
  | `RECEIVABLE_OVERDUE` | quelqu'un tarde à me rembourser | moyenne |
  | `RECEIVABLE_DUE_SOON` | un remboursement attendu tombe dans les 7 jours | moyenne |

  Facteurs : montant en retard (ou dû), date, jours, reste à rembourser. La clé contient la date de l'échéance la plus
  ancienne non couverte : une fois celle-ci payée, l'échéance suivante en retard crée une nouvelle alerte.
  « Budget épuisé » montre aussi un facteur `debts_due`.
- **Stratégies** : avalanche (taux le plus élevé d'abord : le moins d'intérêts) et boule de neige (plus petite dette
  d'abord : des victoires rapides). Sans `monthly_budget`, seul l'ordre est donné. Avec, une simulation mois par mois :
  intérêts du mois, puis le minimum de chaque échéancier, puis tout le reste à la dette prioritaire. Réponse :
  `months`, `total_interest`, mois où chaque dette est soldée, `cheapest` et `interest_saved`. Si le budget ne couvre
  pas les minimums, ou si un mois ne fait pas baisser le total dû, la stratégie est `feasible: false`.
- **Robustesse** : clé d'idempotence sur la création d'une dette et d'un remboursement ; ligne de la dette verrouillée
  pendant un remboursement ; dette d'un autre utilisateur = 404 ; suppression logique (dette ou remboursement :
  le solde est recalculé) ; `extra="forbid"` partout.

## Préparé pour la suite
`debts_service.debts_due_total(...)` et la synthèse serviront au **simulateur d'achat** et aux **prévisions** ; elles
sont déjà utilisées par le budget du jour.

## Vérifier
1. `cd backend && pytest -v` : **239 tests** passent (47 nouveaux : `test_debts_calculations.py`, `test_debts.py`).
2. `docker compose up --build -d` puis `docker compose exec api alembic upgrade head` (`Running upgrade 0007 -> 0008`).
3. Dans `/docs`, avec un solde de départ de 100 000 et une date de prochain revenu dans 20 jours :
   - `POST /debts` (le premier exemple ci-dessus avec `"principal": "60000"`, `borrowed_on` il y a 60 jours,
     `first_due_date` il y a 5 jours) : le solde passe à 160 000 ; le tableau de bord montre `debts_due` = la première
     échéance (en retard) et le budget disponible baisse d'autant ; `GET /alerts` contient `DEBT_OVERDUE`.
   - `POST /debts/{id}/payments` `{"capital": "15000", "interest": "1500"}` : le solde baisse de 16 500, le reste à
     rembourser de 15 000 seulement, et `GET /transactions` ne contient aucune nouvelle opération.
   - `GET /debts/strategy?monthly_budget=25000` : comparaison des deux stratégies.

Vérifications faites pendant le développement : `pytest` sous Python 3.12 (version de l'image Docker) et 3.13 ;
migrations `0001` → `0008` appliquées sur PostgreSQL 16, `alembic check` sans écart avec les modèles, retour arrière
`0008 → 0007` puis réapplication ; parcours complet (création, idempotence, remboursement, changement d'échéancier,
budget, alertes, stratégies, suppression) rejoué sur PostgreSQL.

## Étape suivante : 6B (mobile)
Plus > Dettes et créances (deux onglets), détail avec historique et échéancier, formulaire, feuille de remboursement
avec clé d'idempotence, comparaison des stratégies, section du tableau de bord, ligne du budget, textes des quatre
alertes, question « Avez-vous des emprunts en cours ? » (onboarding et comptes existants), textes FR/EN et tests.
