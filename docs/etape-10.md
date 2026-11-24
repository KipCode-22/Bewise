# Étape 10 : revenus (questions adaptées, revenus irréguliers, plan d'épargne)

Références : cahier des charges §3.2 (questions de revenus selon la situation), §5.5 (gestion des revenus
irréguliers), §5.6 (plan compatible avec les revenus, réajusté avec l'accord de l'utilisateur).

## Ce qui est livré
### Questions de revenus (§3.2)
- **Profil** (migration `0009`, colonnes facultatives) : `income_frequency` (chaque mois, chaque semaine, chaque jour,
  variable, aucun revenu régulier), `usual_income` (montant habituel ou moyen par mois), `payday` (jour de paie,
  seulement pour un revenu mensuel), `income_sources` (salaire, bourse, aide familiale, activité commerciale, activité
  secondaire, autre). `PATCH /profile/me` les accepte ; `null` efface ; sources sans doublon.
- **Onboarding en 4 étapes** : situation, solde, **revenus**, prochain revenu. L'étape revenus est facultative et
  **adaptée à la situation** :
  - salarié : « Parlons de votre salaire », rythme mensuel proposé, jour de paie, salaire et revenus complémentaires ;
  - étudiant : « Quelles sont vos ressources ? », bourse, aide familiale, activité secondaire ;
  - entrepreneur, commerçant, indépendant : « Comment arrivent vos encaissements ? », rythme variable proposé ;
  - sans emploi : « Avez-vous des aides ou des rentrées d'argent ? », aucun revenu régulier proposé.
- **Profil et paramètres > Mes revenus** et **Plus > Mes revenus > Modifier** : les mêmes questions, à tout moment
  (comptes créés avant l'étape 10 compris).
- **Jour de paie dans le budget** : si la date du prochain revenu est passée ou absente et qu'un jour de paie est
  connu, le budget du jour prend automatiquement la prochaine paie (le 31 devient le dernier jour d'un mois court).
  La carte du budget l'indique (« Date du prochain revenu tirée de votre jour de paie »). Fini l'état « date dépassée »
  chaque mois pour un salarié.

### Revenus irréguliers et plan (§5.5, §5.6) : `GET /api/v1/income/insights`, Plus > Mes revenus
| Élément | Règle |
|---|---|
| Rythme des revenus | blocs de 30 jours (6 au plus) : total et nombre d'entrées ; régularité STABLE (écart < 15 % de la moyenne), VARIABLE (< 40 %), VERY_VARIABLE |
| **Revenu de référence prudent** | avec 3 mois ou plus : le **2e plus bas** (un seul très mauvais mois ne fait pas tout baisser) ; sinon le plus bas ; sans historique : le revenu habituel déclaré, signalé comme tel |
| Budget de référence par jour | (revenu prudent − dépenses essentielles) ÷ 30, arrondi vers le bas |
| **Dépenses essentielles par priorité** | 1) charges récurrentes des catégories essentielles (ramenées au mois), 2) échéances de dettes (minimum mensuel), 3) dépenses courantes essentielles (alimentation, transport…) ; chacune « couverte » ou non par le revenu prudent, dans cet ordre |
| Période de faibles revenus | les 30 derniers jours sous 70 % du revenu de référence : message de priorité à l'essentiel |
| **Réserve de sécurité** | 3 mois de dépenses essentielles si les revenus sont réguliers, 6 mois sinon ; proposition : mettre de côté ce que le dernier mois a rapporté au-delà de la référence ; bouton « Créer ma réserve de sécurité » (objectif pré-rempli) si aucun objectif « réserve / sécurité / urgence » n'existe |
| **Plan des objectifs** | capacité = revenu prudent − essentiel ; elle est répartie par priorité (haute d'abord). Un objectif qui ne reçoit qu'une partie de son effort se voit proposer une échéance plus lointaine où l'effort tient |

**Accord de l'utilisateur** (§5.6) : aucune proposition n'est appliquée automatiquement. Le bouton « Accepter », et lui
seul, modifie l'échéance de l'objectif (`PATCH /goals/{id}`). Un test vérifie que rien ne change avant.

## Décisions
- **Questions facultatives** : `onboarding_completed` ne dépend toujours que de la situation et du solde ; personne
  n'est bloqué.
- **Liste des sources selon la situation** : un étudiant ne voit pas « salaire » en premier, un commerçant voit
  « activité commerciale ».
- **Seuils** (3 et 6 mois de réserve, 70 % pour la période de faibles revenus, 15 % et 40 % pour la régularité) :
  constantes nommées en tête de `income/calculations.py`, à valider avec le client comme les seuils des alertes.
- **Précision** : un montant trimestriel ramené au mois se calcule « × 1 ÷ 3 » et non « × (1/3) » (30 000 donnait
  9 999,999…). Défaut trouvé par un test, corrigé.

## Vérifier
1. `cd backend && pytest -v` : **315 tests** (16 nouveaux), puis `docker compose exec api alembic upgrade head`
   (`Running upgrade 0008 -> 0009`).
2. `cd mobile && flutter analyze && flutter test` : aucune erreur, **148 tests** (10 nouveaux ; le test du parcours
   d'inscription passe par la nouvelle étape revenus).
3. Sur le téléphone : Profil et paramètres > Mes revenus, choisissez « Chaque mois » et un jour de paie ; mettez une
   date de prochain revenu passée : le budget du jour prend la prochaine paie. Plus > Mes revenus : avec au moins un mois
   d'entrées d'argent, le revenu prudent, l'essentiel par priorité, la réserve et le plan des objectifs s'affichent.
