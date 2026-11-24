import 'package:bewise/core/storage/token_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

Future<InMemoryTokenStorage> _open(WidgetTester tester, FakeAuthApi auth) async {
  tester.view.physicalSize = const Size(1200, 3000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final storage = InMemoryTokenStorage(access: 'access', refresh: 'refresh');
  await tester.pumpWidget(buildTestApp(auth: auth, profile: completedProfileApi(), storage: storage));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Plus')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Profil et paramètres'));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.lock_outline_rounded));
  await tester.pumpAndSettle();
  return storage;
}

Future<void> _fill(WidgetTester tester, String proof, String password, String confirm) async {
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), proof);
  await tester.enterText(fields.at(1), password);
  await tester.enterText(fields.at(2), confirm);
  await tester.tap(find.widgetWithText(FilledButton, 'Changer le mot de passe'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('avec le mot de passe actuel : vérifié, puis nouveaux jetons et confirmation', (tester) async {
    final auth = FakeAuthApi();
    final storage = await _open(tester, auth);
    expect(find.textContaining('un email de confirmation sera envoyé'), findsOneWidget);

    await _fill(tester, 'Motdepasse123', 'NouveauMdp456', 'Autre456Mdp');
    expect(find.text('Les mots de passe ne correspondent pas'), findsOneWidget);
    expect(auth.passwordChanges, isEmpty);

    await _fill(tester, 'pas-le-bon', 'NouveauMdp456', 'NouveauMdp456');
    expect(find.text('Mot de passe actuel incorrect.'), findsOneWidget);

    await _fill(tester, 'Motdepasse123', 'NouveauMdp456', 'NouveauMdp456');
    expect(auth.passwordChanges.single, ('Motdepasse123', null, 'NouveauMdp456'));
    expect(await storage.readRefreshToken(), 'refresh-2'); // ce téléphone reste connecté
    expect(find.textContaining('Un email de confirmation vous a été envoyé'), findsOneWidget);
    expect(find.text('Profil et paramètres'), findsOneWidget); // retour au profil
  });

  testWidgets('mot de passe actuel oublié : code reçu par email', (tester) async {
    final auth = FakeAuthApi();
    await _open(tester, auth);
    await tester.tap(find.textContaining('Recevoir un code par email'));
    await tester.pumpAndSettle();
    expect(auth.codeRequests, 1);
    expect(find.textContaining('a été envoyé à alice@example.com'), findsOneWidget);

    await _fill(tester, '000000', 'NouveauMdp456', 'NouveauMdp456');
    expect(find.textContaining('Code incorrect ou expiré'), findsOneWidget);

    await _fill(tester, FakeAuthApi.resetCode, 'NouveauMdp456', 'NouveauMdp456');
    expect(auth.passwordChanges.single, (null, FakeAuthApi.resetCode, 'NouveauMdp456'));
  });
}
