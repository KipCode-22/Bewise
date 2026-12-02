# Étape 14 : serveur en ligne (Vercel + Supabase)

**Objectif** : que l'application fonctionne partout (amis dans d'autres villes), sans que ton PC reste allumé.

| Élément | Où | Rôle |
|---|---|---|
| Serveur FastAPI | **Vercel**, projet `bewise-api` (région Paris `cdg1`) | reçoit les requêtes de l'application, en https |
| Base PostgreSQL | **Supabase**, projet `bewise` (Paris) | garde les données (schéma 0001 → 0012 déjà en place) |
| Emails | **Gmail** (mot de passe d'application) | codes et confirmations de mot de passe |

## Adaptations du code (déjà faites)
- `backend/index.py` : point d'entrée détecté par Vercel ; `backend/vercel.json` : région Paris ;
  `backend/.vercelignore` : les tests et l'environnement local ne sont pas envoyés.
- `TRUST_PROXY_HEADERS=true` : derrière le proxy de Vercel, l'adresse du client est lue dans `X-Real-IP` /
  `X-Forwarded-For` (sinon tous les utilisateurs partageraient la limite « 20 échecs par IP »). Désactivé par défaut :
  sans proxy de confiance, un client pourrait inventer son adresse.
- `DB_SERVERLESS=true` : aucune connexion gardée entre deux requêtes (NullPool) ; avec le *Transaction pooler* de
  Supabase (port 6543), les requêtes préparées sont désactivées automatiquement.

## Réglages du projet Vercel
Déjà enregistrés (non secrets) : `TRUST_PROXY_HEADERS=true`, `DB_SERVERLESS=true`, `SMTP_HOST=smtp.gmail.com`,
`SMTP_PORT=587`, `SMTP_STARTTLS=true`, `ADMIN_2FA_REQUIRED=false`.

**À ajouter toi-même** (Vercel > projet `bewise-api` > Settings > Environment Variables, type **Sensitive**,
environnements Production et Preview) — ce sont des secrets, ils ne passent ni par la conversation ni par Git :

| Nom | Valeur |
|---|---|
| `SECRET_KEY` | une longue valeur aléatoire **nouvelle** (pas celle de ton PC) : `python -c "import secrets; print(secrets.token_urlsafe(48))"` |
| `DATABASE_URL` | Supabase > Connect > **Transaction pooler** (port **6543**), avec `postgresql+psycopg://` au début et `?sslmode=require` à la fin |
| `SMTP_USER` | l'adresse Gmail de l'application |
| `SMTP_PASSWORD` | le mot de passe d'application Gmail (16 lettres) |

## Brancher le dépôt GitHub
Vercel > projet `bewise-api` > Settings > **Git** > Connect Git Repository > GitHub : autoriser Vercel puis installer
l'application Vercel sur le dépôt `KipCode-22/Bewise`. Ensuite, chaque `git push` sur la branche de production
redéploie automatiquement le serveur.

## Après le déploiement
- Vérifier : `https://<adresse-vercel>/health` → `{"status":"ok"}`.
- Créer l'administrateur dans la base Supabase : depuis le PC, avec `DATABASE_URL` (Supabase, *Session pooler*)
  dans `.env`, `docker compose up -d` puis `docker compose exec api python -m app.scripts.create_admin`.
- APK : recompilé avec l'adresse du serveur intégrée (`--dart-define=API_BASE_URL=https://…`) : les amis n'ont
  rien à régler.
- Migrations futures : `alembic upgrade head` depuis le PC avec `DATABASE_URL` pointant vers Supabase, **avant** de
  pousser le code qui en dépend ; chaque nouvelle table reçoit `ENABLE ROW LEVEL SECURITY`.

## Limites de l'offre gratuite
- Vercel Hobby : usage non commercial ; une requête doit finir en moins de 60 s (largement suffisant ici).
- Supabase gratuit : projet mis en pause après 7 jours sans activité (réactivation en un clic) ; 500 Mo de données.
- Gmail : environ 500 emails par jour.
