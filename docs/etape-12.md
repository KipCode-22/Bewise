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
