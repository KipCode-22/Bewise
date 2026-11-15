# Étape 3B : interface des revenus et dépenses (mobile)

## Ce qui est nouveau
- **Accueil** : solde **calculé par le serveur** (solde de départ + revenus reçus − dépenses), totaux reçus et
  dépensés, note sur les revenus attendus (non comptés), et les 5 dernières opérations. Tirer vers le bas rafraîchit.
- **Bouton « Ajouter »** : choix entre une dépense et un revenu, puis formulaire.
- **Historique** (`Tout voir`) : recherche par mot-clé, filtres (dépenses / revenus, ce mois-ci, 7 derniers jours,
  dates au choix, catégorie), regroupement par jour (« Aujourd'hui », « Hier »), chargement progressif au défilement,
  suppression par balayage avec confirmation.
- **Formulaire** (création et modification) : montant, catégorie, date, description. Dépense : moyen de paiement.
  Revenu : source et case « Revenu attendu, pas encore reçu ».

## Décisions importantes
- **Le mobile n'additionne jamais de montants.** Les montants restent du texte (`"2500.00"`) et le solde vient du
  serveur. Après chaque ajout, modification ou suppression, l'application recharge le solde et les listes : il n'y a
  aucun calcul local qui pourrait diverger du serveur.
- **Clé d'idempotence générée à l'ouverture du formulaire** et réutilisée à chaque essai : si le réseau coupe après
  l'envoi, un nouvel appui sur « Enregistrer » ne crée pas de doublon (le serveur renvoie la première opération).
- **Modification = on n'envoie que ce qui a changé** (PATCH). Une ancienne catégorie désactivée n'empêche donc pas de
  corriger un montant.
- **Règles du serveur reprises dans le formulaire** pour guider l'utilisateur avant l'envoi : une dépense exige une
  catégorie ; un revenu confirmé ne peut pas être daté dans le futur ; la source ne concerne que les revenus et le
  moyen de paiement que les dépenses. Le serveur reste l'autorité : il revérifie tout.
- **Recherche avec pause** (400 ms) : une requête par lettre tapée serait inutile.
- **Noms de catégories traduits** à partir du `code` stable renvoyé par le serveur (« food » → Alimentation / Food) ;
  les catégories personnelles gardent leur nom.
- **Couleurs sémantiques** : vert pour les revenus, rouge pour les dépenses, réservées aux montants et à leurs pastilles.

## Fichiers
`features/transactions/` (data, application, presentation) · `features/categories/` · `shared/widgets/` (pastilles
de catégorie, champ à sélecteur) · `core/utils/idempotency.dart` · routes `/transactions`, `/transactions/new`,
`/transactions/edit` dans `core/router/app_router.dart` · accueil mis à jour.

## Vérifier
1. Backend lancé avec la migration `0003` appliquée (`docker compose exec api alembic upgrade head`).
2. Depuis `mobile/` : `flutter analyze` puis `flutter test` (les tests utilisent de fausses API : pas de réseau).
3. Sur le téléphone : ajouter une dépense de 2 500 avec la catégorie Alimentation → le solde baisse de 2 500 ;
   ajouter un revenu « attendu » → le solde ne change pas et la note « attendus, non comptés » apparaît ;
   la modifier en revenu reçu (désactiver la case) → le solde augmente ; supprimer une opération → le solde est recalculé.
4. Couper le Wi-Fi puis appuyer sur « Enregistrer » : message d'erreur réseau ; le rétablir et réessayer : une seule
   opération est créée.
