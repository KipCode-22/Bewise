# beWise

Application mobile intelligente de gestion des finances personnelles.
Flutter (mobile) · FastAPI (API) · PostgreSQL (base de données).

## Lancer le backend (Docker)

```bash
cp .env.example .env          # puis éditer les mots de passe
docker compose up --build
```
- API : http://localhost:8000/health · Documentation interactive : http://localhost:8000/docs
- Base : http://localhost:8000/health/db doit répondre `{"status":"ok","database":"up"}`

## Tests backend (sans Docker)

```bash
cd backend
python -m venv .venv && source .venv/bin/activate    # Windows : .venv\Scripts\activate
pip install -r requirements-dev.txt
pytest
```

## Mobile

Voir `docs/etape-0.md`.

## Étape 1 : authentification et rôles

```bash
docker compose up --build -d
docker compose exec api alembic upgrade head          # crée les tables
docker compose exec api python -m app.scripts.create_admin   # crée un compte ADMIN
```
Testez ensuite l'API sur http://localhost:8000/docs (bouton « Authorize » pour coller l'access token).
Les tests (`pytest`) utilisent SQLite en mémoire : ils n'ont pas besoin de Docker.
Explications détaillées : `docs/etape-1.md`.

## Étape 2 : profil, onboarding, catégories

```bash
docker compose up --build -d
docker compose exec api alembic upgrade head     # crée user_profiles et categories + catégories communes
```
Explications détaillées : `docs/etape-2.md`.

## Étape 2B : interface mobile

Voir `docs/etape-2b.md` (installation des dépendances, réglages Android, direction visuelle, tests).

## Étape 3 : revenus et dépenses

```bash
docker compose up --build -d
docker compose exec api alembic upgrade head     # crée la table transactions
```
Explications détaillées : `docs/etape-3.md`.

## Étape 3B : interface des revenus et dépenses

Voir `docs/etape-3b.md`. Aucune nouvelle dépendance Flutter : `flutter pub get` suffit.

## Étape 4 : tableau de bord

Voir `docs/etape-4.md`. Aucune nouvelle migration ni dépendance : recopiez `backend/` et `mobile/lib`, `mobile/test`.

## Étape 4B : navigation

Voir `docs/etape-4b.md`. Migration `0004` à appliquer (`docker compose exec api alembic upgrade head`).

## Étape 5A : charges récurrentes

Voir `docs/etape-5a.md`. Migration `0005` à appliquer (`docker compose exec api alembic upgrade head`).

## Étape 5B : objectifs d'épargne

Voir `docs/etape-5b.md`. Migration `0006` à appliquer.

## Étape 5C : alertes

Voir `docs/etape-5c.md`. Migration `0007` à appliquer.

## Étape 6A : dettes et créances (serveur)

Voir `docs/etape-6a.md`. Migration `0008` à appliquer (`docker compose exec api alembic upgrade head`).

## Étape 6B : dettes et créances (mobile)

Voir `docs/etape-6b.md`. Aucune nouvelle dépendance Flutter : `flutter pub get` suffit (backend de l'étape 6A requis).

## Étape 7A : simulateur de décision financière (serveur)

Voir `docs/etape-7a.md`. Aucune migration. Le cahier des charges est dans `docs/cahier-des-charges.md`.

## Étape 7B : simulateur de décision financière (mobile)

Voir `docs/etape-7b.md`. Aucune nouvelle dépendance Flutter (backend de l'étape 7A requis, sans migration).

## Étape 8A : prévisions (serveur)

Voir `docs/etape-8a.md`. Aucune migration. Suivi de toutes les exigences du cahier : `docs/feuille-de-route.md`.

## Étape 8B : prévisions (mobile)

Voir `docs/etape-8b.md`. Nouvel onglet « Prévisions ». Aucune nouvelle dépendance Flutter.

## Étape 9 : analyse des habitudes

Voir `docs/etape-9.md`. Plus > Mes habitudes. Aucune migration, aucune nouvelle dépendance.

## Étape 10 : revenus (questions adaptées, revenus irréguliers, plan d'épargne)

Voir `docs/etape-10.md`. Migration `0009` à appliquer (`docker compose exec api alembic upgrade head`).

## Étape 11 : espace d'administration

Voir `docs/etape-11.md`. Migration `0010` à appliquer (`docker compose exec api alembic upgrade head`).

## Étape 12 : renforcement de la sécurité

Voir `docs/etape-12.md`. Migration `0011` à appliquer (`docker compose exec api alembic upgrade head`). Nouvelles
variables facultatives dans `.env.example` (`ADMIN_2FA_REQUIRED`, `SMTP_*`). Police Sora désormais embarquée.

## Étape 13 : guide d'utilisation, statistiques d'administration, APK

Voir `docs/etape-13.md`. Migration `0012` à appliquer (`docker compose exec api alembic upgrade head`).
Plus > Guide d'utilisation ; Administration : utilisateurs connectés maintenant ; adresse du serveur réglable sur
l'écran de connexion (pour l'APK installé sur un téléphone).

## Étape 14 : serveur en ligne (Vercel + Supabase)

Voir `docs/etape-14.md` et `docs/supabase.md`. Le serveur FastAPI est déployable sur Vercel (`backend/index.py`,
`backend/vercel.json`) avec une base Supabase. Nouvelles variables : `TRUST_PROXY_HEADERS`, `DB_SERVERLESS`.
