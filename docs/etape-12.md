# Étape 12 : renforcement de la sécurité (serveur + mobile)

Référence : cahier des charges §3.1 (mot de passe oublié), §8 (sécurité : limitation des tentatives), §11 (actions
sensibles journalisées), et la double authentification des administrateurs prévue à l'étape 11.

## Ce qui est livré

| Sujet | Serveur | Application |
|---|---|---|
| Limitation des tentatives de connexion | 5 échecs en 15 min par compte, 20 par adresse IP → `429` + `Retry-After` | « Trop de tentatives. Réessayez dans N min. » |
| Mot de passe oublié limité | 3 emails par heure et par compte, au-delà rien n'est envoyé | rien ne change : la réponse est toujours la même |
| Double authentification (TOTP) | `GET /auth/2fa`, `POST /auth/2fa/setup`, `/enable`, `/disable` ; champ `otp` à la connexion | Profil > Double authentification ; étape « code » à la connexion |
| 2FA obligatoire pour les administrateurs | `ADMIN_2FA_REQUIRED=true` → les routes `/admin` répondent `403 ADMIN_2FA_REQUIRED` tant qu'elle n'est pas activée | l'écran Administration l'explique et mène à la configuration |
| Tolérance au renouvellement de session | un jeton rejoué dans les 30 s qui suivent sa rotation est refusé **sans** couper les autres sessions | — |
| Vrai envoi d'emails | `SmtpEmailSender` (bibliothèque standard), choisi dès que `SMTP_HOST` est renseigné ; message bilingue | — |
| Polices embarquées | — | Sora (5 graisses, licence OFL) dans `mobile/assets/google_fonts`, téléchargement désactivé |

## Comment ça marche

### Limitation des tentatives
- Le compteur s'appuie sur le **journal d'audit** qui existait déjà (`LOGIN_FAILED`, avec le compte visé et l'adresse
  IP) : pas de nouvelle table, et un redémarrage du serveur ne remet pas les compteurs à zéro.
- La vérification se fait **avant** celle du mot de passe : une fois la limite atteinte, même le bon mot de passe est
  refusé pendant la fenêtre. Sinon, l'attaquant pourrait continuer à essayer et apprendrait le bon mot de passe dès
  qu'il ne recevrait plus `429`.
- **Par compte** : seuls les échecs depuis la dernière connexion réussie comptent (une réussite remet à zéro).
  **Par IP** : protège contre l'essai de nombreux emails différents depuis la même machine.
- `Retry-After` indique le temps restant (au moins 60 s). Le blocage est journalisé (`LOGIN_RATE_LIMITED`).
- Les seuils sont réglables : `LOGIN_MAX_FAILURES_PER_ACCOUNT`, `LOGIN_MAX_FAILURES_PER_IP`, `LOGIN_WINDOW_MINUTES`.

### Double authentification (TOTP, RFC 6238)
- Compatible avec Google Authenticator, Microsoft Authenticator, FreeOTP… : code à 6 chiffres qui change toutes les
  30 secondes. Implémentée dans `app/core/totp.py` avec la bibliothèque standard (`hmac`, `hashlib`) : **aucune
  nouvelle dépendance**. Vérifiée avec les vecteurs officiels de la RFC 6238.
- **Activation en deux temps** : `setup` crée une clé en attente ; elle ne protège le compte qu'après la confirmation
  d'un premier code (`enable`). On ne peut donc pas s'enfermer dehors avec une clé mal recopiée.
- **Connexion** : le code n'est demandé **qu'après** un mot de passe correct (réponse `401` avec `code: OTP_REQUIRED`).
  Un code faux compte comme un échec de connexion : la limitation des tentatives empêche de deviner le code.
- **Anti-rejeu** : le dernier pas de temps accepté est enregistré (`totp_last_step`) ; un code déjà utilisé est refusé.
- Tolérance d'un pas (± 30 s) pour une horloge de téléphone légèrement décalée.
- **Désactiver demande un code valide** : quelqu'un qui aurait volé une session ne peut pas retirer la protection.
- Activation et désactivation sont journalisées (`TWO_FACTOR_ENABLED` / `TWO_FACTOR_DISABLED`).
- Migration `0011` : colonnes `totp_secret`, `totp_enabled`, `totp_last_step` sur `users`.

### Administrateurs
- `ADMIN_2FA_REQUIRED=false` par défaut (pour ne pas bloquer votre environnement de développement) ; **à passer à
  `true` en production**. L'administrateur peut toujours se connecter et activer la protection depuis son profil ;
  seules les routes `/admin` sont fermées en attendant.

### Tolérance de 30 secondes au renouvellement
- Avant : rejouer un refresh token déjà utilisé coupait **toutes** les sessions (signe possible de vol). Mais un
  téléphone qui perd le réseau pendant le renouvellement réessaie avec l'ancien jeton… et déconnectait aussi les autres
  appareils de la personne.
- Maintenant : dans les 30 s qui suivent la rotation, le rejeu est refusé (`401`) **sans** révocation globale
  (journalisé `REFRESH_REUSE_GRACE`). Au-delà, la protection d'origine s'applique. Réglable :
  `REFRESH_REUSE_GRACE_SECONDS`.
- Choix prudent : on n'émet **pas** de nouveau jeton pendant la tolérance (un voleur rapide en profiterait).

### Emails
- Sans `SMTP_HOST` : le code de réinitialisation reste écrit dans les logs (comme avant).
- Avec : envoi réel via `smtplib` (STARTTLS par défaut). Le message est **bilingue** (on ne connaît pas forcément la
  langue de la personne qui a oublié son mot de passe) et reprend les libellés de l'application.
- Une panne du serveur d'email n'échoue pas la requête (la réponse doit rester identique, pour ne rien révéler) :
  l'erreur est écrite dans les logs.
- Variables : `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_FROM`, `SMTP_STARTTLS` (voir
  `.env.example` et `docker-compose.yml`).

### Polices
- Les 5 graisses de Sora sont livrées dans `mobile/assets/google_fonts/` (≈ 46 Ko chacune) et déclarées dans
  `pubspec.yaml`. `google_fonts` les trouve grâce à leur nom ; `main.dart` interdit tout téléchargement
  (`allowRuntimeFetching = false`) et ajoute la licence OFL à la page des licences.
- Aucune nouvelle dépendance : `google_fonts` était déjà là.

## Côté application
- `ApiException` lit maintenant le `code` d'erreur du serveur et l'en-tête `Retry-After`.
- L'intercepteur ajoute le jeton d'accès aux routes `/auth/2fa` (les autres routes `/auth/` restent sans jeton).
- Nouveau dossier `lib/features/security/` : API, état, champ de code (`OtpField`), écran de configuration. La clé est
  affichée par groupes de 4 caractères, sélectionnable et copiable.

## Décisions
- Pas de QR code : il faudrait une nouvelle dépendance, et on ne peut pas scanner l'écran du téléphone avec ce même
  téléphone. La clé se saisit (ou se colle) dans l'application d'authentification.
- Un test existant a été mis à jour (`test_refresh_rotates_token_and_detects_reuse`) : il vérifie maintenant les deux
  cas, le rejeu immédiat (sessions conservées) et le rejeu tardif (toutes les sessions coupées).

## Vérifier
1. `cd backend && pytest -v` : **333 tests** (12 nouveaux : `tests/test_hardening.py`), puis
   `docker compose exec api alembic upgrade head` (`Running upgrade 0010 -> 0011`).
2. `cd mobile && flutter pub get && flutter analyze && flutter test` : aucune erreur, **167 tests** (11 nouveaux :
   `test/security_test.dart`, `test/fonts_test.dart`, 2 dans `test/auth_interceptor_test.dart`).
3. Dans l'application : 6 mauvais mots de passe de suite → « Trop de tentatives ». Profil > Double authentification >
   Configurer, saisissez la clé dans Google Authenticator, confirmez avec le code ; déconnectez-vous puis reconnectez-
   vous : le code est demandé après le mot de passe.
4. Mode avion après une première installation : les titres restent en Sora.

## Ajustement demandé : Prévisions déplacé dans « Plus »
- La barre du bas garde quatre onglets pour les gestes du quotidien : **Accueil, Transactions, Budget, Plus**.
- **Plus > Prévisions** (route `/more/forecasts`), juste au-dessus de **Plus > Mes habitudes** : les deux écrans
  d'analyse sont côte à côte. *Prévisions* regarde vers l'avenir (combien je vais dépenser, mon solde dans 30 jours) ;
  *Mes habitudes* regarde le passé (où est allé mon argent, achats répétés, hausses inhabituelles, pistes d'économie).
- La carte « Prévision (estimation) » de l'accueil reste et ouvre Plus > Prévisions. Le bouton « Analyser mes
  habitudes » des prévisions ouvre l'analyse par-dessus : le retour ramène aux prévisions.
- Tests mis à jour : `navigation_test.dart` (4 onglets), `forecasts_test.dart`, `analysis_test.dart`.

## Correction : réinitialisation du mot de passe par code à 6 chiffres
**Problème constaté** : le « code » envoyé était un jeton aléatoire de 64 caractères, impossible à recopier sur un
téléphone ; et sans serveur SMTP configuré, il n'arrivait par aucun email (il n'était visible que dans les logs).

**Ce qui change**
- Le serveur envoie un **code à 6 chiffres**, valable 30 minutes. L'écran demande **l'email + le code + le nouveau
  mot de passe** ; l'email saisi sur « Mot de passe oublié » est repris automatiquement.
- Sécurité d'un code court :
  - il ne vaut que pour **ce** compte ;
  - **5 mauvais codes l'annulent** (impossible d'essayer le million de combinaisons) ;
  - chaque nouvelle demande annule le code précédent ;
  - toujours 3 demandes par heure au maximum ;
  - le code est stocké sous forme d'empreinte HMAC liée à la clé secrète du serveur, jamais en clair.
- Pas de migration : la table `password_reset_tokens` existante est réutilisée ; les échecs sont comptés dans le
  journal d'audit (`PASSWORD_RESET_FAILED`).
- Un vrai défaut trouvé par les tests et corrigé : la session ne s'enregistre pas automatiquement (`autoflush=False`),
  donc l'échec en cours n'était pas compté ; un `flush()` explicite le corrige.

**Recevoir le code**
- Sans SMTP (développement) : le code est dans les logs du serveur :
  `docker compose logs api | grep "code de réinitialisation"` →
  `[DEV] Aucun serveur SMTP configuré : code de réinitialisation pour alice@… = 904432 (valable 30 min)`.
- Par un vrai email, par exemple avec Gmail : activez la validation en deux étapes du compte Google, créez un
  « mot de passe d'application » (Compte Google > Sécurité), puis dans `.env` :
  ```
  SMTP_HOST=smtp.gmail.com
  SMTP_PORT=587
  SMTP_USER=votre.adresse@gmail.com
  SMTP_PASSWORD=le-mot-de-passe-d-application-de-16-lettres
  SMTP_FROM=beWise <votre.adresse@gmail.com>
  ```
  puis `docker compose up -d` pour relancer le serveur avec ces valeurs.

**Tests** : 338 côté serveur (5 nouveaux dans `test_auth.py`, 1 dans `test_hardening.py`), 169 côté mobile
(`test/password_reset_test.dart`). Parcours réel vérifié sur PostgreSQL : demande → code lu dans les logs → mauvais
code refusé → bon code accepté → l'ancien mot de passe est refusé, le nouveau fonctionne.

## Ajout : changer son mot de passe en étant connecté, avec email de confirmation
**Profil > Mot de passe** (route `/more/profile/password`). Deux façons de prouver qu'on est le titulaire du compte
(quelqu'un qui emprunte un téléphone déverrouillé ne doit pas pouvoir changer le mot de passe) :
1. le **mot de passe actuel** ;
2. s'il est oublié : « Recevoir un code par email » → un **code à 6 chiffres** est envoyé à l'adresse du compte
   (même mécanisme et mêmes protections que « Mot de passe oublié » : 5 erreurs l'annulent, 3 demandes par heure).

Après le changement :
- **ce téléphone reste connecté** (le serveur renvoie de nouveaux jetons), les **autres appareils sont déconnectés** ;
- un **email « Votre mot de passe a été modifié »** est envoyé au titulaire du compte, avec la marche à suivre si ce
  n'est pas lui. Cet email part aussi après une réinitialisation par « Mot de passe oublié ».

Serveur :
- `POST /users/me/password` `{current_password | code, new_password}` → nouveaux jetons ;
- `POST /users/me/password/code` → envoie le code à l'adresse du compte ;
- mauvais mot de passe actuel : `400 WRONG_PASSWORD`, journalisé (`PASSWORD_CHANGE_FAILED`) ; après 5 erreurs en
  15 minutes : `429` ;
- succès journalisé (`PASSWORD_CHANGED`). Aucune migration.

**Emails** : ils ne partent réellement que si `SMTP_HOST` est configuré (voir plus haut, exemple Gmail) ; sinon ils
sont écrits dans les logs du serveur. Vérifié avec un serveur SMTP local de test : les 3 emails (2 confirmations et
1 code) sont bien arrivés à la bonne adresse.

**Tests** : 344 côté serveur (6 nouveaux : `tests/test_change_password.py`), 171 côté mobile
(`test/change_password_test.dart`).

## Ajout : envoi par Gmail facilité et diagnostic
- `.env.example` est préréglé pour Gmail (il ne reste qu'à mettre son adresse et son **mot de passe d'application**).
- Gmail : les espaces du mot de passe d'application (« abcd efgh ijkl mnop ») sont retirés ; si `SMTP_FROM` est vide,
  l'expéditeur est l'adresse de `SMTP_USER` (Gmail refuse un autre expéditeur). Le port 465 (SSL) est aussi accepté.
- Au démarrage, le serveur écrit une ligne qui dit si les emails partent vraiment :
  `Emails : envoi réel par smtp.gmail.com:587 (compte …)` ou `Emails : mode développement …`.
- **Diagnostic** : `docker compose exec api python -m app.scripts.test_email votre.adresse@gmail.com` envoie un email
  de test et, en cas d'échec, explique la cause : configuration non lue (`.env` au mauvais endroit, serveur pas
  relancé), mot de passe refusé par Gmail (il faut un mot de passe d'application), serveur injoignable (pare-feu).
- Tests : 348 côté serveur (4 nouveaux dans `tests/test_hardening.py`).
