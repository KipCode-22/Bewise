# Étape 5C : alertes (serveur + mobile)

## Ce qui est livré
- **Serveur** : `GET /api/v1/alerts` (alertes actuelles) et `POST /api/v1/alerts/dismiss` (masquer une alerte).
  Migration `0007` (table `alert_dismissals`).
- **Mobile** : cloche avec pastille sur l'accueil, écran Alertes (Plus > Alertes), « Pourquoi cette alerte ? »,
  « Ignorer », « Voir » (mène à l'écran concerné), bouton « Voir mes alertes » dans l'onglet Budget.

## Les six alertes
| Alerte | Se déclenche quand | Gravité |
|---|---|---|
| Budget épuisé | le budget disponible est négatif, ou nul alors qu'il y avait de l'argent engagé | haute |
| Budget serré | le budget du jour est inférieur à la moitié de la dépense quotidienne moyenne des 30 derniers jours | moyenne |
| Charge en retard | l'échéance d'une charge est dépassée | haute |
| Charge bientôt due | l'échéance tombe dans les 3 jours | moyenne |
| Objectif en retard | l'échéance est dépassée et la cible n'est pas atteinte | haute |
| Objectif à risque | 14 jours ou moins avant l'échéance et moins de 50 % de la cible | moyenne |

Ces seuils sont des constantes nommées en tête de `alerts/calculations.py` : les changer ne demande qu'une ligne.
Le cahier des charges demande de les valider avec le client (§14) ; ce sont des propositions raisonnables.

## Décisions importantes
- **Les alertes ne sont pas stockées, elles sont recalculées à chaque demande** à partir des données réelles. Elles
  sont donc toujours à jour et disparaissent d'elles-mêmes quand la situation change (charge payée, budget
  reconstitué). On ne stocke que la décision « masquer ».
- **Même calcul que le tableau de bord** : le budget vient du service du tableau de bord. Une alerte ne peut pas
  contredire ce que l'utilisateur voit à l'écran.
- **Explicabilité** (cahier §10) : chaque alerte porte ses « facteurs », les chiffres exacts qui la déclenchent.
  Le bouton « Pourquoi cette alerte ? » les montre.
- **Le serveur n'envoie aucun texte**, seulement un type et des valeurs. Le message est composé dans l'application,
  dans la langue choisie (français ou anglais). Un type d'alerte inconnu (serveur plus récent que l'application) reste
  affichable avec un titre générique.
- **Clé de masquage stable qui fait réapparaître l'alerte quand la situation change** : « charge en retard » inclut
  l'échéance (`charge_overdue:<id>:<date>`), donc payer la charge puis la manquer le mois suivant crée une nouvelle
  alerte ; « budget épuisé » inclut la date du prochain revenu, donc elle revient à chaque nouveau cycle.
- **Rien à signaler sans donnée** : un utilisateur sans solde, charge ni objectif ne reçoit pas d'alerte « budget
  épuisé » alors que son budget vaut zéro.
- **La pastille ne montre aucun faux chiffre** : 0 tant que les alertes se chargent.
- **Toute action sur l'argent recharge les alertes** : ajout ou suppression d'une opération, paiement d'une charge,
  mise de côté pour un objectif.

## « Bientôt » retiré des fonctionnalités disponibles
Charges récurrentes, Objectifs d'épargne et Alertes n'ont plus de pastille « Bientôt » dans Plus, et l'onglet Budget
ne promet plus les alertes. Seuls **Portefeuilles**, **Simulateur** et **Administration** (ADMIN) restent annoncés,
car ils n'existent pas encore. Un test le vérifie.

## Vérifier
1. `cd backend && pytest -v`, puis `docker compose exec api alembic upgrade head` (migration `0007`).
2. `cd mobile && flutter pub get && flutter analyze && flutter test`.
3. Sur le téléphone : créez une charge dont l'échéance est dans 2 jours : la cloche affiche 1. Ouvrez l'alerte, voyez
   « Pourquoi cette alerte ? », puis payez la charge : l'alerte disparaît d'elle-même. Ignorez une autre alerte :
   elle ne revient pas tant que la situation ne change pas.

## Correction : alerte « Budget épuisé » dans les tests des charges
- **Cause** : ce n'était pas un défaut du calcul. Les tests de charges n'avaient aucun solde de départ : solde calculé
  = 0, donc `disponible = 0 - charges dues - 0` est négatif et l'alerte « Budget épuisé » est LÉGITIME. Sans date de
  prochain revenu, le budget regarde les 30 prochains jours : une charge mensuelle de 50 000 en retard compte DEUX
  échéances (la retardataire + celle du mois suivant, à 27 jours), soit 100 000, d'où `-100 000`.
- **Correction** : les 7 tests qui isolent une alerte de charge utilisent maintenant un utilisateur avec un solde
  (`_funded_user`, 500 000). L'alerte n'est ni masquée ni retirée : deux tests ajoutés vérifient qu'elle se déclenche
  bien sans solde (`-50 000`, puis `-100 000`).
- **Défaut distinct, corrigé** : le champ `AlertItem.date` de `alerts/calculations.py` portait le même nom que son type
  `date`. Python 3.12 évalue la valeur par défaut avant l'annotation : `date | None` devenait `None | None` et le
  module échouait à l'import. Un alias de type (`Date = date`) règle le problème.
