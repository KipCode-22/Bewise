# Feuille de route de beWise

Ce document liste **tout ce que demande le cahier des charges** (`docs/cahier-des-charges.md`) et où en est chaque
point. Il est mis à jour à chaque étape : rien ne doit se perdre entre deux sessions de travail.

Légende : ✅ fait · 🚧 en cours · ⏳ à faire · 🔁 décidé pour plus tard (avec la raison)

## Phase 1 – MVP (cahier §12)
| Exigence | Où | Statut |
|---|---|---|
| Inscription, connexion, déconnexion, mot de passe oublié (§3.1) | étape 1, 2B | ✅ |
| Profil et situation à la première utilisation (§3.2) | étape 2, 2B | ✅ |
| Revenus et dépenses, historique, recherche, filtres (§4) | étapes 3, 3B | ✅ |
| Catégories communes et personnelles (§3.3) | étapes 2, 4B | ✅ |
| Tableau de bord de base (§6) | étape 4 | ✅ |

## Phase 2 – Organisation budgétaire
| Exigence | Où | Statut |
|---|---|---|
| Charges récurrentes (§3.3) | étape 5A | ✅ |
| Budget réellement disponible (§5.1) | étapes 4, 5A, 5B, 6A | ✅ |
| Objectifs d'épargne, effort indicatif (§5.6) | étape 5B | ✅ |
| Alertes explicables (§5.1, §10) | étapes 5C, 6A | ✅ |
| Dettes et créances (demande du porteur du projet) | étapes 6A, 6B | ✅ |

## Phase 3 – Fonctions intelligentes
| Exigence | Où | Statut |
|---|---|---|
| Simulateur de décision : immédiat / différé, scénarios, options de financement (§5.2) | étapes 7A, 7B | ✅ |
| Prévisions : dépenses de la semaine et du mois, catégories en hausse, solde futur, capacité d'épargne, incertitude (§5.4, §6) | étapes 8A, 8B | ✅ |
| Analyse des comportements : catégories principales, moyennes jour/semaine/mois, tendances, dépenses récurrentes et petits achats répétés, hausses inhabituelles, pistes d'économie non culpabilisantes (§5.3, §4.2) | étape 9 | ✅ |
| Revenus irréguliers : fréquence et variation des entrées, revenu de référence prudent, charges essentielles prioritaires, réserve de sécurité, objectifs révisables (§5.5) | étape 10 | ✅ |
| Questions de revenus adaptées à la situation (salaire et date de paie, bourse, encaissements variables…) (§3.2) | étape 10 | ✅ |
| Plan d'épargne compatible avec les revenus observés, réajusté avec l'accord de l'utilisateur (§5.6) | étape 10 | ✅ |

## Phase 4 – Administration et renforcement
| Exigence | Où | Statut |
|---|---|---|
| Espace ADMIN dans l'application mobile, visible seulement pour un ADMIN (§2.1, §7.1) | étape 11 | ✅ |
| Vue globale : statistiques agrégées (§7.2) | étape 11 | ✅ |
| Gestion des utilisateurs : recherche, suspension, réactivation (§7.2) | serveur : étape 1 ; mobile : étape 11 | ✅ |
| Gestion des catégories communes (§7.2) | serveur : étape 2 ; mobile : étape 11 | ✅ |
| Paramètres généraux (§7.2) | étape 11 | ✅ |
| Journal d'activité des administrateurs (§7.2) | serveur : étape 1 ; mobile : étape 11 | ✅ |
| Confidentialité : pas d'accès libre aux données financières privées (§7.3) | étape 11 | ✅ |
| Limitation des tentatives de connexion (§8) | étape 12 | ✅ |
| Vrai envoi d'emails (mot de passe oublié) (§3.1) | étape 12 | ✅ |
| Double authentification des administrateurs | étape 12 | ✅ |
| Polices embarquées (usage hors ligne de l'interface) | étape 12 | ✅ |
| Tolérance de 30 s au renouvellement de session (pas de déconnexion générale sur une coupure réseau) | étape 12 | ✅ |

## Décidé pour plus tard
| Sujet | Décision |
|---|---|
| Portefeuilles multiples | 🔁 un seul portefeuille en v1 (décision du porteur du projet) |
| Mode hors ligne avec synchronisation (§8, §14) | 🔁 phase 5 du cahier |
| Mobile Money, import/export de relevés, commande vocale (§14) | 🔁 perspectives d'évolution du cahier |
| Plusieurs devises et pays (§14) | 🔁 l'architecture le permet (devise sur le profil) |
