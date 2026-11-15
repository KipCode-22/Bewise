# Étape 2 : profil, onboarding et catégories

## Routes ajoutées (sous /api/v1)
| Route | Qui | Rôle |
|---|---|---|
| `GET /profile/me` | utilisateur | lit son profil (créé à la première lecture) |
| `PATCH /profile/me` | utilisateur | met à jour : situation, devise, langue, solde de départ + date, prochain revenu |
| `GET /categories` | utilisateur | catégories communes + les siennes (`?type=`, `?include_inactive=`) |
| `POST /categories` | utilisateur | crée une catégorie personnelle |
| `PATCH /categories/{id}` | utilisateur | renomme, désactive, réordonne une catégorie personnelle |
| `GET/POST/PATCH /admin/categories` | ADMIN | gère les catégories communes |

## Décisions importantes
- **`onboarding_completed` est calculé, pas stocké** : il vaut vrai quand situation, solde de départ et
  date du solde sont renseignés. Une valeur stockée pourrait se contredire avec les données ; une valeur
  calculée, jamais.
- **PATCH (modification partielle)** : seuls les champs envoyés changent. On valide l'état final avant
  d'écrire. `extra="forbid"` refuse les champs inconnus au lieu de les ignorer silencieusement.
- **Montants en `Decimal`** (jamais `float`) : les flottants font des erreurs d'arrondi (0.1 + 0.2 ≠ 0.3),
  inacceptables pour de l'argent. L'API renvoie les montants sous forme de texte (`"150000.00"`).
- **Catégories communes et personnelles dans une seule table** : `user_id` vide = commune. Une seule
  requête les liste, et les futures opérations pointeront vers une seule table.
- **`code` des catégories communes** : identifiant technique stable (`food`, `salary`...). L'application
  mobile affichera le nom dans la langue choisie (français/anglais) à partir de ce code.
- **Pas de suppression de catégorie** : plus tard des opérations y seront rattachées. On *désactive*
  (elle disparaît des choix mais l'historique reste lisible). Le *type* (dépense/revenu) n'est pas modifiable.
- **Isolation des données** : la catégorie d'un autre utilisateur répond 404 (pas 403) pour ne pas révéler
  son existence ; un admin ne peut pas modifier les catégories personnelles des utilisateurs.
- **Catégories de départ insérées par la migration** (données de référence), avec un script
  `seed_categories` idempotent pour en ajouter plus tard.

## Vérifier
1. `pytest` (depuis `backend/`) : tout passe.
2. `docker compose exec api alembic upgrade head`.
3. Dans `/docs` : `GET /categories` renvoie 18 catégories ; `PATCH /profile/me` avec
   `{"situation":"STUDENT","opening_balance":"150000","opening_balance_date":"2026-11-01"}` renvoie
   `onboarding_completed: true`.
