# Étape 0 : création du projet mobile

Depuis le dossier `mobile/` (qui contient déjà `lib/` et `test/`) :

```bash
cd mobile
flutter create . --org com.financeapp --project-name bewise --platforms android,ios
flutter pub add flutter_riverpod dio
flutter test
flutter run            # émulateur Android, avec le backend lancé
```

`flutter create .` génère les dossiers `android/`, `ios/` et `pubspec.yaml`, et conserve
nos fichiers `lib/main.dart` et `test/widget_test.dart` s'il vous demande de ne pas les écraser
(sinon, recopiez-les depuis ce dépôt).
