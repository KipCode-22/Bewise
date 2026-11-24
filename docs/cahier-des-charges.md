**CAHIER DES CHARGES**

**Application mobile intelligente de gestion des finances personnelles**

*Document de cadrage fonctionnel et technique*

| **Nature du produit**    | Application mobile (Android et iOS à terme) |
|--------------------------|---------------------------------------------|
| **Public cible initial** | Particuliers au Cameroun                    |
| **Devise de référence**  | Franc CFA – XAF                             |
| **Version du document**  | Version de travail – évolutive              |

# 1. Présentation générale du projet

## 1.1. Contexte

La gestion des finances personnelles représente une difficulté pour de nombreuses personnes, notamment lorsque les revenus sont irréguliers, que les dépenses sont nombreuses ou que les engagements financiers sont difficiles à anticiper. Un simple relevé des dépenses ne suffit pas toujours à aider l'utilisateur à prendre de bonnes décisions.

Le projet consiste à développer une application mobile qui accompagne l'utilisateur dans le suivi de ses revenus et dépenses, l'organisation de son budget, l'analyse de ses habitudes financières et la préparation de ses projets d'épargne.

## 1.2. Vision du produit

L'application doit agir comme un assistant intelligent de finances personnelles. Elle ne doit pas seulement enregistrer les opérations : elle doit aider l'utilisateur à comprendre sa situation, savoir combien il peut raisonnablement dépenser, anticiper les périodes difficiles et progresser vers ses objectifs.

## 1.3. Objectifs

- Centraliser les revenus, les dépenses et les engagements financiers dans un espace personnel.

- Donner une vision claire du solde, des sommes engagées et du budget réellement disponible.

- Aider à prendre des décisions avant une dépense importante.

- Analyser les habitudes de consommation et détecter les évolutions inhabituelles.

- Prévoir les dépenses et l'évolution probable du budget à court et moyen terme.

- Accompagner les personnes ayant des revenus fixes ou irréguliers.

- Permettre la création et le suivi de plusieurs objectifs d'épargne.

## 1.4. Public cible

La première cible est constituée des particuliers vivant au Cameroun : étudiants, salariés, entrepreneurs, commerçants, travailleurs indépendants, personnes sans emploi et toute personne souhaitant mieux organiser ses finances. L'architecture devra permettre, par la suite, une adaptation à d'autres pays et devises.

# 2. Périmètre et principes de fonctionnement

## 2.1. Produit exclusivement mobile

Le produit sera une application mobile. Il n'est pas prévu de développer une plateforme Web d'administration distincte. Les utilisateurs ordinaires et les administrateurs utiliseront la même application et le même écran de connexion. Après authentification, l'application récupérera le rôle attribué au compte et affichera l'interface correspondante.

- Rôle USER : accès à l'espace personnel de gestion des finances.

- Rôle ADMIN : accès à un espace d'administration intégré à l'application mobile.

- Le rôle est attribué et contrôlé par le serveur. Un utilisateur ne peut pas devenir administrateur en modifiant son profil ou l'application.

- Les droits sont vérifiés côté serveur pour chaque opération sensible ; masquer un écran dans l'application ne constitue pas une sécurité suffisante.

## 2.2. Principes de gestion des données financières

- Chaque utilisateur dispose d'un espace privé dont les données ne sont pas accessibles aux autres utilisateurs.

- L'application n'est pas une banque et ne doit pas présenter un solde bancaire réel si aucune connexion à un compte financier n'est disponible.

- Le solde affiché est calculé à partir des opérations saisies ou importées et des soldes de départ déclarés par l'utilisateur.

- Les montants réservés à un objectif ou à une dépense peuvent être suivis virtuellement ; ils ne sont pas considérés comme transférés sur un compte séparé sans intégration effective.

- Les calculs doivent éviter de compter deux fois une dépense, une échéance ou une contribution à l'épargne.

# 3. Création de compte et profil utilisateur

## 3.1. Inscription et authentification

- Création d'un compte à l'aide des informations nécessaires à l'identification et à la connexion.

- Connexion et déconnexion sécurisées.

- Possibilité de réinitialiser le mot de passe selon une procédure sécurisée.

- Gestion de session et protection contre les accès non autorisés.

## 3.2. Profil et situation professionnelle

Lors de la première utilisation, l'application demande à l'utilisateur de préciser sa situation, par exemple :

- Étudiant

- Salarié

- Entrepreneur ou commerçant

- Travailleur indépendant / freelance

- Sans emploi

- Autre situation

Les questions relatives aux revenus sont ensuite adaptées au profil :

- Salarié : salaire, date habituelle de paiement et éventuels revenus complémentaires.

- Étudiant : allocation, bourse, aide familiale, activité secondaire ou autres ressources.

- Entrepreneur, commerçant ou indépendant : sources de revenus, fréquence des encaissements et caractère variable des montants.

- Sans revenu régulier : possibilité d'enregistrer ponctuellement les entrées d'argent et de préciser les aides ou ressources disponibles.

## 3.3. Charges fixes et catégories de dépenses

L'utilisateur peut déclarer ses charges récurrentes : loyer, frais de scolarité, abonnements, remboursements, factures ou autres engagements. Pour chaque charge, il peut renseigner le montant, la fréquence, la prochaine échéance et, si nécessaire, une description.

L'application propose également des catégories de dépenses variables telles que transport, alimentation, électricité, santé, communication, loisirs et achats divers. L'utilisateur peut personnaliser les catégories.

# 4. Gestion des revenus et des dépenses

## 4.1. Enregistrement des revenus

- Ajouter un revenu avec montant, date, source, catégorie éventuelle et description.

- Prendre en charge les revenus réguliers et ponctuels.

- Modifier ou supprimer une opération selon les droits du propriétaire du compte.

- Consulter l'historique des revenus et filtrer les opérations.

## 4.2. Enregistrement des dépenses

- Ajouter une dépense avec montant, date, catégorie, description facultative et moyen de paiement éventuel.

- Associer une dépense à une catégorie personnalisée ou prédéfinie.

- Modifier ou supprimer une opération.

- Consulter les dépenses par période, catégorie ou mot-clé.

- Identifier les dépenses récurrentes et les petites dépenses répétées.

## 4.3. Historique et recherche

L'utilisateur dispose d'un historique consultable par jour, semaine, mois ou période personnalisée. Il peut rechercher une opération, filtrer par catégorie ou type (revenu/dépense) et corriger les informations en cas d'erreur.

# 5. Fonctionnalités intelligentes

## 5.1. Budget réellement disponible – « Combien puis-je dépenser ? »

Cette fonctionnalité estime le montant que l'utilisateur peut dépenser sans compromettre ses engagements proches ou ses objectifs. Elle distingue le solde calculé, les charges à venir, les montants réservés et le budget disponible.

Les éléments pris en compte comprennent notamment :

- Solde de départ déclaré et opérations enregistrées depuis ce solde.

- Revenus effectivement reçus ; les revenus attendus sont présentés séparément comme prévisions.

- Dépenses et échéances restant à payer sur la période.

- Sommes que l'utilisateur a choisi de réserver pour des charges ou objectifs.

- Nombre de jours avant le prochain revenu attendu, lorsque cette information est connue.

L'écran peut afficher le solde estimé, les prochaines charges, les montants réservés, le budget disponible et une recommandation indicative de dépense quotidienne. Des alertes peuvent signaler un budget faible, un dépassement, une échéance proche ou un risque pour un objectif. Les règles de calcul devront être définies précisément lors de la conception et éviter tout double comptage.

## 5.2. Simulateur de décision financière

Avant un achat, l'utilisateur peut saisir le montant envisagé, la date, la catégorie et préciser si la dépense est essentielle ou facultative. L'application estime les conséquences de cet achat sur le solde prévisionnel, le budget disponible et les objectifs d'épargne.

- Comparer l'effet d'un achat immédiat et d'un achat différé.

- Tester des scénarios, par exemple une réduction de 15 % des dépenses alimentaires.

- Comparer plusieurs options d'achat ou de financement lorsque les données sont disponibles.

- Présenter les hypothèses utilisées et laisser la décision finale à l'utilisateur.

## 5.3. Analyse des comportements financiers

L'application analyse les opérations afin de faire ressortir :

- Les principales catégories de dépenses.

- Les moyennes quotidiennes, hebdomadaires et mensuelles.

- Les tendances et variations d'une période à l'autre.

- Les dépenses récurrentes et les petits achats répétés.

- Les augmentations inhabituelles ou anomalies potentielles.

- Les catégories dans lesquelles une économie pourrait être réalisée.

Les recommandations doivent être compréhensibles, concrètes et non culpabilisantes. Elles ne doivent pas inciter automatiquement à réduire des dépenses essentielles. Toute économie estimée doit être présentée comme une estimation et non comme un résultat garanti.

## 5.4. Prévision des dépenses et du solde

À partir de l'historique disponible, des charges récurrentes et des revenus connus, l'application peut estimer les dépenses de la semaine ou du mois, les catégories susceptibles d'augmenter, le solde futur et la capacité d'épargne probable.

Les prévisions doivent afficher leur période, leurs hypothèses et leur niveau d'incertitude. Si l'historique est insuffisant, l'application doit l'indiquer et éviter de produire une prédiction présentée comme fiable.

## 5.5. Gestion des revenus irréguliers

Cette fonctionnalité s'adresse notamment aux entrepreneurs, commerçants, freelances et personnes dont les revenus varient. Elle permet d'enregistrer chaque encaissement, d'observer les variations mensuelles et d'estimer un revenu de référence prudent.

- Analyser la fréquence et la variation des entrées d'argent.

- Aider à prioriser les charges essentielles.

- Proposer la constitution progressive d'une réserve de sécurité.

- Adapter les recommandations de dépenses et les objectifs d'épargne aux revenus réellement reçus.

- Permettre de réviser les objectifs pendant les périodes de faibles revenus.

## 5.6. Objectifs d'épargne et dépenses planifiées

L'utilisateur peut créer plusieurs objectifs : achat d'un ordinateur, frais de scolarité, voyage, fonds d'urgence, moto ou autre projet. Chaque objectif comporte un montant cible, une échéance éventuelle, une priorité, le montant déjà épargné et un historique des contributions.

- Afficher la progression et le montant restant.

- Calculer un effort d'épargne hebdomadaire ou mensuel indicatif.

- Proposer un plan compatible avec les revenus et dépenses observés.

- Réajuster les propositions lorsque la situation financière évolue.

- Demander l'accord de l'utilisateur avant toute modification de son plan.

# 6. Tableau de bord utilisateur

Le tableau de bord présente une synthèse de la situation financière, notamment :

- Total des revenus du mois.

- Total des dépenses du mois.

- Solde calculé à partir des opérations enregistrées.

- Charges à venir et échéances proches.

- Budget disponible estimé et recommandation quotidienne.

- Progression des objectifs d'épargne.

- Répartition des dépenses par catégorie.

- Évolution des revenus et dépenses dans le temps.

- Prévisions et alertes pertinentes.

Les informations essentielles doivent être visibles rapidement, avec des graphiques simples et lisibles. Les prévisions et montants estimés doivent être distingués des opérations réellement enregistrées.

# 7. Espace d'administration intégré à l'application mobile

## 7.1. Accès et rôles

L'administration est intégrée dans la même application mobile. L'administrateur se connecte depuis l'écran de connexion habituel. Le serveur vérifie le rôle du compte et autorise l'accès à l'interface ADMIN.

La création ou l'attribution d'un compte administrateur doit être réservée à un mécanisme sécurisé défini par le responsable du système. Aucun utilisateur ne doit pouvoir modifier lui-même son rôle.

## 7.2. Fonctionnalités de l'administrateur

- Vue globale : nombre total de comptes, utilisateurs actifs, volume global d'utilisation et statistiques agrégées.

- Gestion des utilisateurs : recherche de comptes, consultation des informations de support nécessaires, suspension et réactivation selon les autorisations.

- Gestion des catégories : ajout, modification, organisation ou désactivation des catégories communes.

- Paramètres généraux : devise de référence, règles générales de budget, paramètres de notifications et autres configurations.

- Journal d'activité : suivi des connexions administrateur et des modifications sensibles.

## 7.3. Confidentialité et limites d'accès

L'administrateur ne doit pas disposer automatiquement d'un accès libre aux détails des revenus, dépenses, soldes ou objectifs privés de chaque utilisateur. Les statistiques globales doivent être agrégées ou anonymisées lorsque cela est possible. Un accès exceptionnel à une donnée individuelle doit être justifié, autorisé selon une procédure définie et enregistré dans un journal d'audit.

# 8. Exigences non fonctionnelles

- Sécurité : authentification robuste, mots de passe stockés sous forme hachée, communications chiffrées et contrôle des autorisations.

- Confidentialité : isolation des données de chaque utilisateur et collecte limitée aux informations nécessaires.

- Performance : affichage fluide des écrans courants et temps de réponse raisonnables.

- Ergonomie : interface simple, claire, adaptée aux utilisateurs ayant des niveaux variés de maîtrise numérique.

- Fiabilité : validation des montants, dates et opérations ; prévention des incohérences et doublons.

- Disponibilité : mécanismes de sauvegarde et de restauration des données.

- Évolutivité : possibilité d'ajouter de nouvelles fonctionnalités et de prendre en charge d'autres devises ou marchés.

- Accessibilité réseau : prévoir une stratégie adaptée aux connexions instables ; le mode hors ligne pourra être défini dans une phase ultérieure.

# 9. Architecture technique envisagée

L'architecture est proposée à titre indicatif et pourra être ajustée après étude technique. Elle repose sur une application mobile unique, un backend central et une base de données commune avec séparation stricte des données par utilisateur.

| **Composant**      | **Rôle**                                                  | **Technologies envisagées**                   |
|--------------------|-----------------------------------------------------------|-----------------------------------------------|
| Application mobile | Interface USER et interface ADMIN selon le rôle           | Flutter (à confirmer)                         |
| Backend / API      | Authentification, règles métier, calculs, autorisations   | Python / FastAPI (à confirmer)                |
| Base de données    | Stockage des profils, opérations, objectifs et paramètres | PostgreSQL (à confirmer)                      |
| Analyse de données | Indicateurs, statistiques et prévisions                   | Pandas, NumPy, puis Scikit-learn si pertinent |
| Hébergement        | Déploiement, sauvegardes et disponibilité                 | Cloud à choisir                               |

Le backend doit appliquer les contrôles d'accès à toutes les opérations sensibles. Une architecture modulaire simple (monolithe modulaire) est recommandée pour le démarrage ; le découpage en microservices ne sera envisagé que si la charge ou les besoins du produit le justifient.

# 10. Principes algorithmiques

- Calculs budgétaires : règles explicites pour distinguer solde, charges dues, sommes réservées et budget disponible.

- Statistiques descriptives : agrégations par période et catégorie, moyennes, écarts et évolutions.

- Détection d'anomalies : comparaison avec les habitudes historiques, en tenant compte du volume de données.

- Prévisions : méthodes statistiques ou séries temporelles lorsque l'historique est suffisant.

- Optimisation des objectifs : calcul d'efforts d'épargne réalistes en fonction des ressources et engagements.

- Explicabilité : afficher les facteurs principaux qui motivent une alerte ou une recommandation.

# 11. Règles de gestion principales

- Une opération financière appartient à un seul utilisateur et ne peut être consultée ou modifiée que par celui-ci, sauf procédure exceptionnelle autorisée.

- Une dépense enregistrée diminue le solde calculé ; une suppression ou correction doit recalculer les indicateurs concernés.

- Un revenu attendu n'est pas assimilé à un revenu reçu.

- Une charge récurrente future est affichée comme engagement à venir et n'est pas déduite une seconde fois si elle a déjà été enregistrée comme dépense payée.

- Une somme réservée virtuellement pour un objectif n'est pas une sortie d'argent tant qu'une transaction correspondante n'a pas été enregistrée.

- Les prévisions sont indicatives et ne remplacent pas les décisions de l'utilisateur.

- Les changements de rôle et les actions administratives sensibles doivent être autorisés et journalisés.

# 12. Phases de réalisation proposées

**Phase 1 – MVP :** Inscription, profil, revenus, dépenses, catégories, historique et tableau de bord de base.

**Phase 2 – Organisation budgétaire :** Charges récurrentes, budget disponible, alertes et objectifs d'épargne.

**Phase 3 – Fonctions intelligentes :** Simulateur, analyse des habitudes, revenus irréguliers et premières prévisions.

**Phase 4 – Administration et renforcement :** Espace ADMIN mobile, gestion des comptes et catégories, journaux d'activité, sécurité et tests.

**Phase 5 – Optimisation et évolution :** Amélioration des modèles, ergonomie, éventuel mode hors ligne, intégrations financières et extension géographique.

# 13. Critères d'acceptation

- Un utilisateur peut créer un compte, se connecter et accéder uniquement à son espace personnel.

- Un utilisateur peut enregistrer, consulter, modifier et supprimer ses revenus et dépenses.

- Les totaux et soldes sont recalculés correctement après chaque opération.

- Les charges futures, sommes réservées et budgets disponibles sont présentés sans double comptage.

- L'utilisateur peut créer et suivre plusieurs objectifs d'épargne.

- Les fonctions de simulation et d'analyse affichent clairement leurs hypothèses et limites.

- Un compte ADMIN accède à l'interface d'administration dans la même application mobile.

- Un compte USER ne peut pas accéder aux fonctions ADMIN, même en contournant l'interface.

- Les données financières détaillées restent privées et les accès exceptionnels sont contrôlés et journalisés.

- Les principales actions sont testées sur les appareils et versions de systèmes retenus.

# 14. Perspectives d'évolution

- Saisie rapide des opérations par commande vocale ou assistant conversationnel.

- Intégration éventuelle de services Mobile Money (MTN MoMo, Orange Money), sous réserve des API, autorisations et conditions techniques disponibles.

- Importation ou exportation de relevés et rapports.

- Mode hors ligne avec synchronisation sécurisée.

- Outils pédagogiques et conseils de gestion financière.

- Prise en charge de plusieurs devises et adaptation à d'autres pays.

# 15. Points à préciser lors des prochaines étapes

- Nom définitif de l'application, identité visuelle et langues proposées.

- Méthode exacte d'inscription et de vérification des comptes.

- Règles détaillées de calcul du budget disponible et des alertes.

- Politique de conservation, sauvegarde et suppression des données.

- Nombre et niveaux de rôles administratifs éventuels.

- Choix définitif des technologies, de l'hébergement et des coûts.

- Priorisation détaillée des fonctionnalités pour la première version.

**Note :** Ce cahier des charges constitue une base de travail évolutive. Les nouvelles décisions fonctionnelles, techniques et organisationnelles prises au cours du projet devront être intégrées dans les versions suivantes.
