# Étape 4B : navigation, onglet Plus, nom sur l'accueil

## Ce qui est nouveau
- **Barre du bas** : Accueil, Transactions, Budget, Plus. Chaque onglet garde sa pile d'écrans et son état
  (défilement, texte de recherche, filtres) grâce à `StatefulShellRoute`.
- **Bouton « Ajouter »** : sur Accueil et Transactions seulement.
- **Plus** : Profil et paramètres, Portefeuilles, Catégories, Charges récurrentes, Objectifs d'épargne, Simulateur,
  Administration (visible uniquement pour un ADMIN) et Déconnexion avec confirmation.
- **Accueil** : « Bonjour, » + le nom choisi ; sinon la partie de l'email avant le @.
- **Écrans réels** : Profil et paramètres (nom, langue, date du prochain revenu) et Catégories (lister, ajouter,
  renommer, désactiver). Les autres entrées affichent « Bientôt disponible ».
- **Budget** : le budget du jour détaillé avec sa formule.
- **Serveur** : champ facultatif `display_name` (60 caractères) dans `GET/PATCH /api/v1/profile/me`, migration `0004`.

## Décisions importantes
- **Ajouter un onglet (ex. Prévisions)** : une valeur dans `AppTab` + sa branche dans `app_router.dart`. Les `switch`
  sont exhaustifs : un oubli ne compile pas.
- **Formulaires d'ajout et de modification hors de la barre** : ils s'ouvrent en plein écran.
- **Le rôle ADMIN n'est qu'un confort d'affichage** : le serveur reste l'autorité et refuse toute route d'administration
  à un non-ADMIN, que l'entrée soit visible ou non.
- **Nom facultatif, effacé par un nom vide** ; la route reste `/profile/me` (pas de doublon `/me/profile`).
- **Catégories** : les communes sont verrouillées (gérées par l'administrateur) ; seules les personnelles se renomment
  et se désactivent (pas de suppression : l'historique reste lisible).

## Vérifier
1. `cd backend && pytest -v` puis `docker compose exec api alembic upgrade head` (migration `0004`).
2. `cd mobile && flutter analyze && flutter test`.
3. Sur le téléphone : changer d'onglet conserve la recherche saisie ; Plus > Profil : saisir un nom, il apparaît sur
   l'accueil ; avec un compte ADMIN, « Administration » apparaît dans Plus ; Déconnexion demande confirmation.
