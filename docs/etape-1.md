# Étape 1 : authentification et rôles (USER / ADMIN)

## Ce que fait cette étape
Inscription, connexion, déconnexion, renouvellement de session, mot de passe oublié, profil
(`/users/me`), et deux routes réservées à l'ADMIN (lister les comptes, activer/désactiver un compte).
Toutes les routes sont sous `/api/v1`. Documentation interactive : `/docs`.

## Concepts clés

**Hachage du mot de passe (Argon2).** On ne stocke jamais un mot de passe, mais son « hash » : une
empreinte à sens unique, volontairement lente à calculer (pour décourager les attaques par essais
massifs) et salée (deux mêmes mots de passe donnent deux hash différents). Même si la base fuit,
les mots de passe ne sont pas lisibles.

**Deux jetons, deux rôles.**
- *Access token* (JWT, 15 min) : un « badge » signé par le serveur, envoyé dans l'en-tête
  `Authorization: Bearer ...`. Le serveur vérifie la signature sans interroger la base. Durée courte :
  s'il est volé, il expire vite.
- *Refresh token* (aléatoire, 30 jours) : sert uniquement à obtenir un nouvel access token. Stocké
  **haché** en base, donc révocable (déconnexion, compte désactivé) et à **rotation** : chaque usage
  en produit un nouveau. Si un ancien jeton est rejoué (signe de vol possible), toutes les sessions
  de l'utilisateur sont coupées.

**RBAC (contrôle d'accès par rôle).** Le rôle vit en base, jamais choisi par le client (l'inscription
crée toujours un USER ; un ADMIN se crée uniquement par script serveur). À chaque requête on relit
l'utilisateur en base : un compte désactivé ou rétrogradé perd ses droits immédiatement, même avec un
jeton encore valide (un test le démontre). `require_admin` protège toutes les routes d'`/admin`.

**Anti-fuite d'information.** Même message pour « email inconnu » et « mauvais mot de passe » ;
temps de calcul égalisé (hash factice) ; « mot de passe oublié » répond toujours pareil.

**Journal d'audit.** Les actions sensibles (inscription, échecs de connexion, changement de statut
par un admin, etc.) sont écrites dans `audit_logs`, dans la même transaction que l'action elle-même.

## Architecture du code
`router.py` (HTTP) → `service.py` (règles métier) → `repository.py` (requêtes SQL) → `models.py` (tables).
Chaque couche n'a qu'une responsabilité, ce qui rend le code testable et évolutif.

## Pas encore couvert (volontairement)
- Limitation du nombre de tentatives (anti force brute) : prévu à l'étape de durcissement.
- Vrai envoi d'emails : pour l'instant le jeton de réinitialisation s'affiche dans les logs de l'API
  (`docker compose logs api`).
- 2FA / ré-authentification des actions ADMIN sensibles : à l'étape de l'espace admin.
- Détail : une nouvelle tentative réseau sur `/refresh` après un timeout peut être vue comme un rejeu
  et couper la session. Acceptable pour l'instant ; une courte période de grâce pourra être ajoutée.

## Vérifier
1. `pytest` (depuis `backend/`) : tous les tests passent.
2. `docker compose exec api alembic upgrade head` puis création d'un admin avec le script.
3. Dans `/docs` : inscrivez un utilisateur, connectez-vous, cliquez « Authorize », appelez
   `/users/me` (OK) puis `/admin/users` (403 pour un USER, 200 pour l'admin).
