# Étape 3 : revenus et dépenses (backend)

## Routes ajoutées (sous /api/v1/transactions, utilisateur connecté)
| Route | Rôle |
|---|---|
| `POST /transactions` | crée un revenu ou une dépense (en-tête optionnel `Idempotency-Key`) |
| `GET /transactions` | historique : filtres `type`, `status`, `category_id`, `date_from`, `date_to`, mot-clé `q`, pagination `limit`/`offset` |
| `GET /transactions/{id}` | détail |
| `PATCH /transactions/{id}` | correction (le type n'est pas modifiable) |
| `DELETE /transactions/{id}` | suppression (logique) |
| `GET /transactions/summary` | totaux d'une période : revenus, dépenses, solde net, revenus attendus |
| `GET /transactions/balance` | solde calculé actuel |

Jour, semaine, mois ou période libre : le mobile calcule `date_from` / `date_to`, le serveur filtre.

## Décisions importantes
- **Montant toujours positif, c'est le `type` qui donne le sens** (REVENU ou DÉPENSE). Plus simple à
  valider, et impossible d'avoir une « dépense négative » ambiguë. Une contrainte `CHECK (amount > 0)`
  protège aussi la base elle-même.
- **Statut `CONFIRMED` / `EXPECTED`** : un revenu *attendu* (bourse annoncée, salaire à venir) ne compte
  pas dans le solde (règle du cahier §11). Pour le confirmer, on le modifie en indiquant la date réelle.
  Seuls les revenus peuvent être attendus ; les charges futures viendront avec les charges récurrentes.
- **Le solde n'est jamais stocké, il est calculé** : solde de départ + revenus confirmés - dépenses.
  Ainsi une suppression ou une correction est automatiquement prise en compte, sans risque d'incohérence
  entre un total stocké et les opérations. Les sommes sont faites par PostgreSQL (`SUM`), sans charger
  toutes les opérations en mémoire.
- **Règle de date du solde** : seules comptent les opérations datées du jour du solde de départ ou après ;
  le solde déclaré est celui du *début* de cette journée.
- **Suppression logique** (`deleted_at`) : la ligne reste en base mais disparaît de partout. On garde une
  trace, et un futur « annuler la suppression » reste possible.
- **Idempotence** : si le téléphone envoie une création, perd le réseau avant la réponse et réessaie, il
  renvoie la même `Idempotency-Key` (un UUID généré à l'ouverture du formulaire). Le serveur reconnaît la
  requête et renvoie l'opération existante (code 200) au lieu d'en créer une seconde.
- **Validation de l'état final** : lors d'une correction, on vérifie le résultat complet (ex. une dépense
  ne peut pas perdre sa catégorie). Une opération ancienne peut garder une catégorie désormais désactivée ;
  on ne peut simplement plus la choisir pour une nouvelle opération.
- **Moyen de paiement** : liste validée par l'API (espèces, Mobile Money, banque, carte, autre), stockée
  en texte : ajouter une valeur plus tard ne demande aucune migration.
- **Isolation** : toute requête SQL est filtrée par utilisateur ; l'opération d'un autre répond 404.

## Vérifier
1. `pytest -v` (depuis `backend/`) : tout passe.
2. `docker compose exec api alembic upgrade head` : `Running upgrade 0002 -> 0003`.
3. Dans `/docs` : créez une dépense, consultez `GET /transactions/balance`, supprimez la dépense, relisez le solde.
