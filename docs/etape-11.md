# Étape 11 : espace d'administration dans l'application (serveur + mobile)

Référence : cahier des charges §2.1 (même application, rôle vérifié par le serveur), §7 (fonctions de
l'administrateur), §7.3 (confidentialité), §11 (actions sensibles journalisées).

## Ce qui est livré
**Plus > Administration**, visible seulement pour un ADMIN (et protégé par le serveur, qui refuse toute route
`/admin` à un autre rôle, quoi qu'affiche l'application). Cinq onglets :

| Onglet | Serveur | Contenu |
|---|---|---|
| Vue globale | `GET /admin/stats` | comptes (total, actifs, suspendus, administrateurs, nouveaux et connectés sur 30 jours), configuration terminée, nombres d'opérations, d'objectifs, de dettes, de charges ; inscriptions des 6 derniers mois |
| Utilisateurs | `GET /admin/users?q=&active=&role=` | recherche dans l'email, dernière connexion, suspension (avec confirmation) et réactivation, **accès support** |
| Catégories | `/admin/categories` (étape 2) | catégories communes : ajouter, renommer, désactiver, réactiver |
| Paramètres | `GET/PATCH /admin/settings` | devise et langue par défaut des nouveaux comptes, seuils des alertes, notifications (réservé) |
| Journal | `GET /admin/audit-logs?action=` | les actions sensibles, filtrables : connexions, échecs, accès support (avec motif), changements de statut, de paramètres, de catégories |

## Confidentialité (cahier §7.3)
- **Aucune route d'administration ne renvoie de montant.** Les statistiques sont des nombres de comptes et
  d'enregistrements ; un test vérifie qu'un montant saisi n'apparaît nulle part dans les réponses.
- **Accès exceptionnel justifié et journalisé** : `POST /admin/users/{id}/support-access` exige un motif (10 caractères
  au moins). L'accès est écrit dans le journal (qui, sur qui, motif, adresse IP) **avant** que la réponse soit envoyée.
  La réponse se limite à des informations de support : situation, langue, devise, configuration terminée, nombres
  d'opérations, d'objectifs, de dettes, de charges, dates de première et de dernière activité.
- L'écran rappelle en permanence que les données financières des utilisateurs restent privées.

## Paramètres généraux (cahier §7.2)
- Table `app_settings` (migration `0010`), vide au départ : une clé absente vaut sa valeur par défaut, définie dans le
  code (`admin/settings.py`) avec son type et ses bornes.
- **Ils agissent vraiment** : la devise et la langue par défaut s'appliquent aux nouveaux profils ; les seuils
  (« charge bientôt due », « échéance de dette proche », « budget serré », « objectif à risque ») sont lus par les
  alertes. Un test change le seuil de 3 à 10 jours et vérifie qu'une charge due dans 8 jours déclenche alors l'alerte.
- **Tout ou rien** : toutes les valeurs d'une demande sont validées avant d'en écrire une seule ; l'ancienne et la
  nouvelle valeur sont journalisées.

## Décisions
- Le serveur reste l'autorité : le rôle est relu en base à chaque requête (étape 1), et toutes les routes `/admin`
  passent par `require_admin`. Un test vérifie le refus (403) de chaque nouvelle route pour un USER.
- `admin/service.py` a été réorganisé (imports en tête de fichier) en ajoutant les nouvelles fonctions.
- Deux tests existants ont été mis à jour, comme aux étapes 5C et 7B : l'entrée Administration n'est plus
  « Bientôt », et l'écran ouvert est le vrai.
- **Reste pour l'étape 12** : double authentification des administrateurs, limitation des tentatives de connexion.

## Vérifier
1. `cd backend && pytest -v` : **321 tests** (6 nouveaux : `test_admin.py`), puis
   `docker compose exec api alembic upgrade head` (`Running upgrade 0009 -> 0010`).
2. `cd mobile && flutter analyze && flutter test` : aucune erreur, **156 tests** (8 nouveaux : `test/admin_test.dart`).
3. Avec un compte ADMIN (`docker compose exec api python -m app.scripts.create_admin`) : Plus > Administration.
   Faites un accès support avec un motif, puis ouvrez le Journal : l'accès y figure avec son motif. Changez un seuil
   d'alerte dans Paramètres : le Journal montre l'ancienne et la nouvelle valeur.
