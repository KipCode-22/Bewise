import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

Future<void> _openForgot(WidgetTester tester, FakeAuthApi auth) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(buildTestApp(auth: auth, profile: FakeProfileApi()));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Mot de passe oublié ?'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('mot de passe oublié : l\'email est repris, le code à 6 chiffres suffit', (tester) async {
    final auth = FakeAuthApi();
    await _openForgot(tester, auth);
    await tester.enterText(find.byType(TextFormField), 'alice@example.com');
    await tester.tap(find.text('Recevoir un code'));
    await tester.pumpAndSettle();
    expect(find.textContaining('un code à 6 chiffres'), findsOneWidget);

    await tester.tap(find.text('Saisir le code'));
    await tester.pumpAndSettle();
    expect(find.text('alice@example.com'), findsOneWidget); // pas besoin de retaper l'email

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(1), '48ab29'); // seuls les chiffres sont acceptés
    await tester.enterText(fields.at(2), 'NouveauMdp456');
    await tester.tap(find.text('Mettre à jour le mot de passe'));
    await tester.pumpAndSettle();
    expect(find.text('Saisissez les 6 chiffres du code'), findsOneWidget);
    expect(auth.resets, isEmpty);

    await tester.enterText(fields.at(1), '111111');
    await tester.tap(find.text('Mettre à jour le mot de passe'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Code incorrect ou expiré'), findsOneWidget);

    await tester.enterText(fields.at(1), FakeAuthApi.resetCode);
    await tester.tap(find.text('Mettre à jour le mot de passe'));
    await tester.pumpAndSettle();
    expect(auth.resets.single, ('alice@example.com', FakeAuthApi.resetCode));
    expect(find.text('Mot de passe mis à jour'), findsOneWidget);
  });

  testWidgets('« J\'ai déjà un code » sans email : il faut le saisir', (tester) async {
    final auth = FakeAuthApi();
    await _openForgot(tester, auth);
    await tester.tap(find.text('J\'ai déjà un code'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(3));
    await tester.enterText(fields.at(1), FakeAuthApi.resetCode);
    await tester.enterText(fields.at(2), 'NouveauMdp456');
    await tester.tap(find.text('Mettre à jour le mot de passe'));
    await tester.pumpAndSettle();
    expect(find.text('Saisissez votre adresse email'), findsOneWidget);
    expect(auth.resets, isEmpty);
    expect(find.text('Recevoir un nouveau code'), findsOneWidget);
  });
}
