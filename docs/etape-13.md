# Étape 13 : guide d'utilisation, statistiques d'administration, APK

## 1. Guide d'utilisation (Plus > Guide d'utilisation)
- 16 rubriques, en français et en anglais (selon la langue choisie dans le profil) : bien démarrer, accueil,
  enregistrer une opération, budget, charges récurrentes, objectifs, dettes et créances, revenus, prévisions,
  habitudes, simulateur, alertes, catégories, compte et sécurité, vos données, questions fréquentes.
- Chaque rubrique se déplie : un résumé d'une phrase, puis des points concrets qui reprennent les **noms exacts**
  des boutons et des écrans (vérifiés dans le code).
- Le contenu est dans `mobile/lib/features/guide/data/guide_content.dart` : pour le modifier, il suffit d'éditer
  ce fichier (un test vérifie que chaque texte existe dans les deux langues).

## 2. Administration : utilisateurs connectés et autres indicateurs
**Comment on sait qui est connecté.** Le serveur note la dernière activité de chaque compte (`users.last_seen_at`,
migration `0012`) à chaque requête authentifiée, au plus une fois par minute (pour ne pas écrire en base à chaque
écran). « Connecté maintenant » = actif dans l'application ces 5 dernières minutes.

Vue globale, dans l'ordre :

| Bloc | Indicateurs |
|---|---|
| **Connectés maintenant** (mis en avant) | comptes actifs ces 5 dernières minutes |
| Activité | actifs sur 24 h, sur 7 jours, connectés sur 30 jours, appareils connectés (sessions ouvertes) |
| Inscriptions et comptes | comptes, actifs, suspendus, administrateurs, nouveaux (30 j), configuration terminée |
| Utilisation | opérations (total, 30 j), objectifs actifs, dettes et créances, charges récurrentes |
| Sécurité (24 h) | échecs de connexion, connexions bloquées, codes « mot de passe oublié », mots de passe changés, comptes avec double authentification |
| Situation des utilisateurs | étudiants, salariés, commerçants… (et « pas encore renseignée ») |
| Inscriptions par mois | les 6 derniers mois |

Liste des utilisateurs : un point vert « En ligne », sinon la date de dernière activité.
**Toujours aucun montant** : ce sont des nombres de comptes et d'événements (cahier §7.3). Tirer vers le bas
actualise.

## 3. APK
- **Permission Internet** ajoutée au manifeste principal : sans elle, l'APK final ne pouvait faire aucune requête
  (elle n'existait que pour le mode développement).
- **http:// autorisé** (`usesCleartextTraffic`) pour joindre un serveur sur le réseau local. En production, servir
  l'API en https:// et retirer cette ligne.
- **Adresse du serveur réglable dans l'application** : écran de connexion > « Serveur : … ». L'application vérifie
  qu'un serveur beWise répond (`/health`) avant d'enregistrer l'adresse, et l'enregistre pour les lancements suivants.
- Nom affiché sous l'icône : « beWise ».

### Utiliser l'APK sur ton téléphone
1. PC et téléphone sur le **même Wi-Fi**. Lance le serveur : `docker compose up -d` puis
   `docker compose exec api alembic upgrade head` (migration `0012`).
2. Trouve l'adresse IP du PC : `ipconfig` (Windows) → « Adresse IPv4 », par exemple `192.168.1.20`.
3. Autorise le port 8000 dans le pare-feu Windows (une fois, dans PowerShell en administrateur) :
   `New-NetFirewallRule -DisplayName "beWise API" -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow`
4. Vérifie depuis le navigateur du téléphone : `http://192.168.1.20:8000/health` doit afficher `{"status":"ok"}`.
5. Installe l'APK (autoriser « sources inconnues »), ouvre l'application, touche « Serveur : … » en bas de l'écran
   de connexion, saisis `192.168.1.20:8000`, puis « Vérifier et enregistrer ».

Pour recompiler toi-même : `cd mobile && flutter build apk --release` (le fichier est dans
`mobile/build/app/outputs/flutter-apk/app-release.apk`). On peut aussi fixer l'adresse à la compilation :
`flutter build apk --release --dart-define=API_BASE_URL=http://192.168.1.20:8000`.

L'APK est signé avec la clé de débogage (suffisant pour l'installer et le tester). Pour le Play Store, il faudra
créer une clé de signature dédiée.

## Vérifier
1. `cd backend && pytest -v` : **350 tests**, puis `docker compose exec api alembic upgrade head`
   (`Running upgrade 0011 -> 0012`).
2. `cd mobile && flutter analyze && flutter test` : aucune erreur, **178 tests** (nouveaux : `guide_test.dart`,
   `server_address_test.dart`, 2 dans `admin_test.dart`).
