# Étape 2B : interface mobile (connexion, inscription, onboarding)

## Installation (une seule fois)
Depuis `mobile/` :
```bash
flutter pub add flutter_riverpod dio go_router flutter_secure_storage google_fonts intl:any
flutter pub add flutter_localizations --sdk=flutter
flutter pub get
```
Android, deux réglages dans le projet généré par `flutter create` :
1. `android/app/build.gradle(.kts)` : `minSdk = 23` (requis par flutter_secure_storage).
2. Connexion HTTP en clair vers votre PC (développement seulement) : dans
   `android/app/src/debug/AndroidManifest.xml`, ajoutez `android:usesCleartextTraffic="true"`
   sur la balise `<application ...>`. Sans cela, l'émulateur répond « Connexion impossible ».

Lancer : backend démarré (`docker compose up`), puis `flutter run`.
Téléphone réel : `flutter run --dart-define=API_BASE_URL=http://IP_DE_VOTRE_PC:8000`.

## Direction visuelle
- **Idée** : un outil d'argent sobre et chaleureux, qui ne ressemble pas à une banque.
- **Couleurs** : vert profond `#0B4F43` (confiance, croissance) ; jaune « soleil » `#F2B01E` (accent, utilisé
  seulement pour les points d'attention) ; fonds clairs légèrement verts `#F1F5F3` ; rouge hibiscus `#C8323F`
  et vert `#17834F` réservés aux montants (dépenses/revenus) aux étapes suivantes. Mode sombre complet.
- **Signature** : un motif de losanges, présent uniquement sur le bandeau des écrans d'accès, l'écran de
  démarrage et la carte du solde. Un seul élément mémorable, le reste reste calme.
- **Typographie** : Sora (géométrique, affirmée) pour les titres et les montants ; police système pour le texte
  courant (lisibilité maximale). Sora est téléchargée au premier lancement : pour un usage hors ligne en production,
  embarquez-la dans `assets/` (le fichier de thème l'explique).
- **Ergonomie** : cibles tactiles ≥ 48 px ; formulaires validés en ligne avec des messages qui disent quoi corriger ;
  bouton de chargement qui garde sa couleur ; états annoncés aux lecteurs d'écran ; bandeau réduit quand le clavier
  s'ouvre ; textes en français et en anglais (changement de langue en direct dans l'onboarding).

## Architecture (par fonctionnalité)
```
lib/core/       thème, textes FR/EN, réseau (Dio + renouvellement auto du jeton), stockage sécurisé, routeur
lib/shared/     composants réutilisables (champ, bouton, bandeau, logo, motif)
lib/features/   auth, profile (onboarding), home, splash  ->  data / application / presentation
```
- **Riverpod** : « fournisseurs » d'état partagés ; l'état de session (`AuthController`) et le profil
  (`ProfileController`) pilotent l'application.
- **go_router** : le routeur décide seul de la page à afficher (déconnecté, onboarding à faire, accueil) à partir de l'état.
  Aucun écran n'appelle « va à l'accueil » : c'est l'état qui commande.
- **Jetons** : stockés dans le coffre chiffré du téléphone (Keystore/Keychain), jamais en clair. L'intercepteur
  renouvelle l'access token tout seul ; il traite les erreurs une par une pour ne consommer qu'**une** fois le
  refresh token (le serveur en change à chaque usage).
- **Montants** : gardés en texte (`"150000"`) du serveur à l'écran. Aucun calcul avec des `double`.
- **Réseau coupé au démarrage** : on ne déconnecte pas l'utilisateur, on propose « Réessayer ».

## Vérifier
```bash
cd mobile
flutter analyze
flutter test
```
Attendu : aucune erreur d'analyse, 11 tests passés (7 d'interface, 4 d'intercepteur réseau).

Test manuel (backend lancé) : inscription -> onboarding en 3 étapes -> accueil avec le solde -> déconnexion ->
reconnexion (l'onboarding n'est plus demandé). Mot de passe oublié : le code s'affiche dans `docker compose logs api`.
