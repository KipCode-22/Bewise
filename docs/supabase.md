# Base de données sur Supabase

Le serveur beWise (FastAPI) garde **sa propre authentification** (comptes, codes à 6 chiffres, double authentification,
journal). Supabase sert uniquement de **base PostgreSQL hébergée**, à la place du conteneur `db` local.

## Ce qui est en place
- Projet Supabase **`bewise`** (référence `fsdyosfrcrwwiapvzqie`, région Paris `eu-west-3`, offre gratuite), dans
  l'organisation « Lurosan's Org ».
- Schéma complet des migrations `0001` → `0012` (16 tables, 18 catégories communes), `alembic_version` = `0012`.
  Vérifié : empreinte du schéma (colonnes, types, contraintes, index, énumérations, catégories) **identique** à celle
  d'une base créée par `alembic upgrade head` puis contrôlée par `alembic check`.
- **Row Level Security activé sur toutes les tables, sans aucune règle** : l'API web automatique de Supabase
  (PostgREST, clés `anon` / `authenticated`) ne voit **rien** (vérifié : 0 ligne visible avec le rôle `anon`).
  Le serveur beWise se connecte avec le rôle propriétaire `postgres`, qui n'est pas concerné par RLS.
  La remarque « RLS Enabled No Policy » du tableau de bord Supabase est donc **voulue**.
- **Ne jamais** utiliser les clés `anon`/`service_role` de Supabase dans l'application mobile : l'application parle
  uniquement au serveur beWise.

## Brancher le serveur sur Supabase
1. Tableau de bord Supabase > projet `bewise` > **Project Settings > Database > Reset database password** :
   choisir un mot de passe (le garder pour soi, jamais dans un commit).
2. Bouton **Connect** (en haut) > **Session pooler** : copier l'URI. Elle ressemble à
   `postgresql://postgres.fsdyosfrcrwwiapvzqie:[YOUR-PASSWORD]@aws-0-eu-west-3.pooler.supabase.com:5432/postgres`.
   - Utiliser le **Session pooler (port 5432)** : il fonctionne en IPv4 (Docker Desktop sous Windows n'a souvent pas
     d'IPv6, nécessaire pour la connexion « directe ») et accepte les requêtes préparées de psycopg (le *Transaction
     pooler*, port 6543, les casse).
3. Dans `.env` (racine du projet), ajouter en remplaçant `[YOUR-PASSWORD]` et en adaptant le préfixe :
   ```
   DATABASE_URL=postgresql+psycopg://postgres.fsdyosfrcrwwiapvzqie:MOT_DE_PASSE@aws-0-eu-west-3.pooler.supabase.com:5432/postgres?sslmode=require
   ```
   Si le mot de passe contient des caractères spéciaux (`@ : / # ? %`), les encoder (ex. `@` → `%40`) ou choisir un
   mot de passe sans ces caractères.
4. `docker compose up -d`, puis vérifier : `docker compose exec api alembic current` doit afficher `0012 (head)`.
5. Créer le compte administrateur **dans cette base** (c'est une base neuve, vide) :
   `docker compose exec api python -m app.scripts.create_admin`.

Pour revenir à la base locale : mettre la ligne `DATABASE_URL` en commentaire, puis `docker compose up -d`.

## Migrations futures
La base Supabase suit Alembic comme la base locale : après un nouveau fichier dans `backend/alembic/versions/`,
`docker compose exec api alembic upgrade head` (avec `DATABASE_URL` pointant vers Supabase). Toute nouvelle table
doit recevoir `ALTER TABLE … ENABLE ROW LEVEL SECURITY;` dans sa migration.

## Données existantes
La base Supabase est **neuve** : les comptes de la base locale (`finance_db`) n'y sont pas. Pour les transférer, un
`pg_dump --data-only` de la base locale puis un import est possible (à faire ensemble si besoin).
