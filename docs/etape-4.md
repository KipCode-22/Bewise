# Étape 4 : tableau de bord (phase 1 du cahier)

## Ce qui est nouveau
**Serveur** : `GET /api/v1/dashboard?month=AAAA-MM&as_of=AAAA-MM-JJ` renvoie en un seul appel :
solde calculé, bilan du mois (revenus, dépenses, différence), comparaison avec le mois précédent,
dépenses par catégorie (triées, avec leur part en %), une ligne par jour (revenus et dépenses) et le
**budget du jour** indicatif.

**Mobile** : l'accueil affiche, sous le solde, le budget du jour, le bilan du mois avec navigation entre les
mois, la répartition par catégorie (barres) et l'évolution jour après jour (petit graphique).

## Décisions importantes
- **Un seul appel, tout calculé par la base et le serveur.** Moins d'allers-retours sur un réseau instable, et
  le mobile ne calcule aucun montant : il dessine ce qu'on lui donne.
- **Règle du budget du jour** (validée en début de projet) :
  `disponible = solde calculé − charges dues avant le prochain revenu − sommes réservées`,
  `par jour = disponible ÷ jours restants`, arrondi à l'unité **inférieure** (prudence : mieux vaut
  recommander 33 333 que 33 334). Jours restants : du jour même à la veille du prochain revenu, au minimum 1.
- **Honnêteté de l'estimation.** Charges récurrentes et sommes réservées arrivent à l'étape suivante ; elles valent
  0 pour l'instant, et la réponse contient des « hypothèses » (`charges_included: false`) que l'écran affiche
  (« estimation indicative »). Une estimation n'est jamais présentée comme un fait.
- **Quatre états du budget** : `OK`, `EXHAUSTED` (plus rien avant le prochain revenu), `NO_DATE` (date inconnue),
  `DATE_PASSED` (date dépassée). Pour les deux derniers, l'écran propose de choisir la date.
- **Le revenu attendu reste une prévision** : il apparaît à part et n'entre ni dans le solde ni dans le bilan.
- **Date locale envoyée par le téléphone** (`as_of`, tolérance d'un jour) : « aujourd'hui » dépend du fuseau.
- **Variation en % absente (null) quand le mois précédent est vide** : afficher « +∞ % » n'aurait aucun sens.
- **Pas de mois futur** (422) ; une ligne par jour sans trou ; jours futurs du mois en cours non renvoyés.
- **Graphiques sans dépendance** : barres dessinées avec Flutter lui-même (aucune bibliothèque à installer).

## Vérifier
1. `cd backend && pytest -v` : environ 21 nouveaux tests (calculs purs + route), dont l'isolation entre utilisateurs
   et les mois invalides. Aucune nouvelle migration, aucune nouvelle bibliothèque.
2. `docker compose up --build -d`, puis dans `/docs` : `GET /api/v1/dashboard` avec un utilisateur connecté.
3. Mobile : `flutter analyze` et `flutter test` ; sur le téléphone, ajouter une dépense recharge le bilan et les barres ;
   les chevrons changent de mois ; sans date de prochain revenu, le bouton « Choisir la date » apparaît.
