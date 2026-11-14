import 'package:bewise/core/network/api_exception.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

Future<void> _enterCredentials(WidgetTester tester) async {
  await tester.enterText(find.byType(TextFormField).at(0), 'alice@example.com');
  await tester.enterText(find.byType(TextFormField).at(1), 'Motdepasse123');
}

// finder traite les espaces insécables comme des espaces normales
Finder texteMontant(String attendu) => find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          widget.data != null &&
          widget.data!.replaceAll(RegExp('[\u00A0\u202F]'), ' ') == attendu,
    );

void main() {
  testWidgets('affiche la connexion quand il n\'y a pas de session', (tester) async {
    _useTallScreen(tester);
    await tester.pumpWidget(buildTestApp(auth: FakeAuthApi(), profile: FakeProfileApi()));
    await tester.pumpAndSettle();

    expect(find.text('Content de vous revoir'), findsOneWidget);
    expect(find.text('Se connecter'), findsOneWidget);
  });

  testWidgets('une connexion réussie mène à l\'onboarding si le profil est incomplet', (tester) async {
    _useTallScreen(tester);
    final auth = FakeAuthApi();
    await tester.pumpWidget(buildTestApp(auth: auth, profile: FakeProfileApi()));
    await tester.pumpAndSettle();

    await _enterCredentials(tester);
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();

    expect(auth.loginCalls, 1);
    expect(find.text('Quelle est votre situation ?'), findsOneWidget);
  });

  testWidgets('des identifiants refusés affichent une erreur claire', (tester) async {
    _useTallScreen(tester);
    final auth = FakeAuthApi(loginError: const ApiException(statusCode: 401));
    await tester.pumpWidget(buildTestApp(auth: auth, profile: FakeProfileApi()));
    await tester.pumpAndSettle();

    await _enterCredentials(tester);
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();

    expect(find.text('Email ou mot de passe incorrect.'), findsOneWidget);
    expect(find.text('Content de vous revoir'), findsOneWidget); // on reste sur la connexion
  });

  testWidgets('une panne réseau est expliquée à l\'utilisateur', (tester) async {
    _useTallScreen(tester);
    final auth = FakeAuthApi(loginError: const ApiException(isNetwork: true));
    await tester.pumpWidget(buildTestApp(auth: auth, profile: FakeProfileApi()));
    await tester.pumpAndSettle();

    await _enterCredentials(tester);
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Connexion impossible'), findsOneWidget);
  });

  testWidgets('l\'inscription refuse deux mots de passe différents sans appeler l\'API', (tester) async {
    _useTallScreen(tester);
    final auth = FakeAuthApi();
    await tester.pumpWidget(buildTestApp(auth: auth, profile: FakeProfileApi()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Créer un compte'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'bob@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'Motdepasse123');
    await tester.enterText(find.byType(TextFormField).at(2), 'Autre-chose-456');
    await tester.tap(find.widgetWithText(FilledButton, 'Créer un compte'));
    await tester.pumpAndSettle();

    expect(find.text('Les mots de passe ne correspondent pas'), findsOneWidget);
    expect(auth.registerCalls, 0);
  });

  testWidgets('la configuration puis la déconnexion bouclent la boucle', (tester) async {
    _useTallScreen(tester);
    final auth = FakeAuthApi();
    final profile = FakeProfileApi();
    // Session déjà ouverte : l'application démarre directement connectée.
    final storage = InMemoryTokenStorage(access: 'access', refresh: 'refresh');
    await tester.pumpWidget(buildTestApp(auth: auth, profile: profile, storage: storage));
    await tester.pumpAndSettle();

    // Étape 1 : situation
    expect(find.text('Quelle est votre situation ?'), findsOneWidget);
    await tester.tap(find.text('Étudiant(e)'));
    await tester.pump();
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();

    // Étape 2 : solde de départ
    expect(find.text('Combien avez-vous aujourd\'hui ?'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '150000');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();

    // Étape 3 : prochain revenu (facultatif)
    expect(find.text('Quand attendez-vous votre prochain revenu ?'), findsOneWidget);
    await tester.tap(find.text('Terminer'));
    await tester.pumpAndSettle();

    expect(profile.lastUpdate?['situation'], 'STUDENT');
    expect(profile.lastUpdate?['opening_balance'], '150000');
    expect(find.text('Bonjour Alice'), findsOneWidget);
    // expect(find.textContaining('FCFA'), findsOneWidget);
    // Utilisez le texte exact du montant que vous vérifiez :
    // expect(find.text('150 000 FCFA'), findsOneWidget);
    expect(texteMontant('150 000 FCFA'), findsOneWidget);

    // Déconnexion
    await tester.tap(find.byTooltip('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(auth.logoutCalls, 1);
    expect(find.text('Content de vous revoir'), findsOneWidget);
    expect(await storage.readAccessToken(), isNull);
  });

  testWidgets('le montant de départ invalide bloque l\'étape', (tester) async {
    _useTallScreen(tester);
    final storage = InMemoryTokenStorage(access: 'access', refresh: 'refresh');
    await tester.pumpWidget(buildTestApp(auth: FakeAuthApi(), profile: FakeProfileApi(), storage: storage));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Salarié(e)'));
    await tester.pump();
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), 'abc');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();

    expect(find.text('Montant invalide'), findsOneWidget);
  });
}
