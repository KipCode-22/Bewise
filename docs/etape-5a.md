# Étape 5A : charges récurrentes (serveur + mobile)

## Ce qui est livré
- **Serveur** : `GET/POST /api/v1/recurring-charges`, `GET/PATCH/DELETE /recurring-charges/{id}`,
  `POST /recurring-charges/{id}/pay` et `/skip`. Migration `0005`. Le budget du jour **déduit** désormais les
  charges à payer avant le prochain revenu (ou dans les 30 jours si la date est inconnue).
- **Mobile** : Plus > Charges récurrentes (liste, ajout, modification, suspension, suppression), paiement d'une
  échéance, passage d'une échéance, charges déduites visibles sur l'accueil et dans l'onglet Budget.

## Décisions importantes
- **Une charge garde sa « prochaine échéance non traitée ».** La payer ou la passer la fait avancer. C'est ce qui
  évite de compter deux fois : une échéance payée devient une vraie dépense et disparaît des engagements à venir.
- **Le mobile nomme l'échéance qu'il traite** (`occurrence_date`). Un double appui ou une nouvelle tentative après une
  coupure réseau désigne une échéance déjà traitée : le serveur répond 409 et rien n'est créé en double.
- **Paiement en une seule transaction SQL** : la dépense est créée et la charge avance, ou rien ne change.
  La ligne de la charge est verrouillée pendant l'opération.
- **Loyer du 31** : le jour voulu est mémorisé (`anchor_day`). Le 31 janvier donne le 28 février, puis revient au
  31 mars. Vérifié sur des cas réels (mois courts, passage d'année).
- **Une échéance en retard compte une seule fois** (c'est une dette, pas plusieurs) ; une charge hebdomadaire compte
  chaque échéance avant le prochain revenu.
- **Échéance unique** (frais de scolarité) : elle se termine après son paiement.
- **Montants en texte côté mobile.** Le paiement n'envoie le montant et la date que s'ils diffèrent de ceux prévus.
- **Rien n'est supprimé pour de bon** : une charge supprimée disparaît de la liste, mais les dépenses déjà payées
  gardent leur lien et restent dans l'historique.
- **Le budget dit ce qu'il ne sait pas encore** : les charges sont comptées ; les sommes réservées pour des objectifs
  d'épargne ne le sont pas encore, et l'écran le dit (« estimation indicative »).

## Pas encore là (étapes 5B et 5C)
- **Objectifs d'épargne** et sommes réservées (elles seront aussi retranchées du budget du jour).
- **Alertes** (échéance proche, budget qui s'épuise).

## Vérifier
1. `cd backend && pytest -v`, puis `docker compose exec api alembic upgrade head` (migration `0005`).
2. `cd mobile && flutter pub get && flutter analyze && flutter test`.
3. Sur le téléphone : Plus > Charges récurrentes > Ajouter « Loyer » 50 000, chaque mois, dans 5 jours.
   Le budget du jour baisse (l'accueil affiche « Charges déduites »). La marquer payée : une dépense apparaît dans
   Transactions, le solde baisse, la prochaine échéance est dans un mois. Réappuyer ne crée pas de doublon.

## Corrections après les premiers tests
- **Erreurs Hero** : les quatre boutons flottants (Accueil, Transactions, Catégories, Charges) avaient le même tag
  d'animation par défaut. Chacun a désormais son tag (`core/navigation/hero_tags.dart`).
- **Test du paiement** : l'Accueil est masqué quand on paie depuis l'onglet Plus ; Riverpod met alors ses données
  en pause et ne les recharge qu'au retour. Le test vérifie maintenant le rechargement en revenant sur l'Accueil.
  L'application, elle, était correcte : le budget se recalcule dès qu'on revient sur l'écran.
- **Champ Catégorie** : les tests touchent le champ par sa clé (`FieldKeys.category`), plus son étiquette.
