# Étape 5B : objectifs d'épargne (serveur + mobile)

## Ce qui est livré
- **Serveur** : `GET/POST /api/v1/goals`, `GET/PATCH/DELETE /goals/{id}`, `POST /goals/{id}/contributions`.
  Migration `0006` (tables `savings_goals` et `goal_contributions`).
- **Mobile** : Plus > Objectifs d'épargne : liste avec progression, détail avec historique, création et modification,
  « Mettre de côté », « Retirer », archivage et suppression. L'onglet Budget et la carte de l'accueil montrent la somme
  mise de côté.
- **Budget du jour** : il retranche maintenant les charges à venir ET les sommes mises de côté. L'avertissement
  « estimation indicative » disparaît : plus rien n'est ignoré dans le calcul.

## Décisions importantes
- **Épargne virtuelle** (cahier §2) : aucun argent ne bouge. La somme mise de côté reste dans le **solde** mais est
  retranchée du **budget disponible** : ce n'est pas une sortie d'argent.
- **Pas de double comptage** (cahier §10) : seuls les objectifs ACTIFS réservent de l'argent. Quand l'achat est fait, on
  l'enregistre comme une dépense **puis on archive l'objectif** : la réservation cesse de compter, la dépense baisse
  le solde. Jamais les deux à la fois. L'écran l'explique avant d'archiver.
- **Somme mise de côté calculée, jamais stockée** : ajouts moins retraits, à partir de l'historique. Elle ne peut
  pas se contredire avec les données, et une correction se fait par une écriture inverse (l'historique est conservé).
- **On ne met pas de côté de l'argent qu'on n'a pas** : solde calculé moins déjà réservé. On ne retire pas plus que ce
  qui est de côté. Le serveur vérifie ; le mobile guide à la saisie.
- **Effort conseillé arrondi à l'unité SUPÉRIEURE** (arrondir vers le bas ferait rater la cible), alors que le budget
  du jour s'arrondit vers le BAS (par prudence). L'effort est indicatif : rien n'est imposé.
- **Clé d'idempotence par ouverture de la feuille** : un nouvel appui après une coupure réseau ne met pas la somme de côté
  deux fois (le serveur répond 200 avec le même résultat).
- **Tri** : actifs d'abord, puis priorité, puis échéance la plus proche. Les objectifs archivés passent en dernier.
- **Suppression logique** : la réservation cesse aussitôt de compter ; rien n'est détruit.

## Vérifier
1. `cd backend && pytest -v` (nouveaux : calculs d'épargne, routes `/goals`, budget), puis
   `docker compose exec api alembic upgrade head` (migration `0006`).
2. `cd mobile && flutter pub get && flutter analyze && flutter test`.
3. Sur le téléphone, avec un solde de départ de 100 000 et une date de prochain revenu à 10 jours :
   le budget du jour est de 10 000 ; créez « Ordinateur » (300 000) et mettez 30 000 de côté : le budget passe à 7 000
   et le solde reste à 100 000. Archivez l'objectif : le budget revient à 10 000.
