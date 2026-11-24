import 'package:bewise/core/l10n/app_strings.dart';
import 'package:bewise/core/network/api_exception.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/features/security/data/two_factor_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 3000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

Future<void> _openTwoFactor(WidgetTester tester, FakeTwoFactorApi api) async {
  _tall(tester);
  await tester.pumpWidget(buildTestApp(
    auth: FakeAuthApi(),
    profile: completedProfileApi(),
    storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
    twoFactor: api,
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Plus')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Profil et paramètres'));
  await tester.pumpAndSettle();
  final entry = find.text('Double authentification');
  await tester.ensureVisible(entry);
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

void main() {
  test('messages : trop de tentatives, code faux', () {
    final fr = AppStrings(const Locale('fr'));
    final en = AppStrings(const Locale('en'));
    const limited = ApiException(statusCode: 429, code: 'TOO_MANY_ATTEMPTS', retryAfter: Duration(seconds: 500));
    expect(fr.apiError(limited), 'Trop de tentatives. Réessayez dans 9 min.');
    expect(en.apiError(const ApiException(statusCode: 429)), contains('Too many attempts'));
    expect(fr.apiError(const ApiException(statusCode: 401, code: 'OTP_INVALID')), 'Code de vérification incorrect.');
    expect(fr.apiError(const ApiException(statusCode: 401)), 'Email ou mot de passe incorrect.');
    expect(
      const TwoFactorSetup(secret: 'ABCDEFGHIJ', otpauthUri: '').groupedSecret,
      'ABCD EFGH IJ',
    );
  });

  testWidgets('connexion avec double authentification : le code est demandé après le mot de passe', (tester) async {
    _tall(tester);
    final auth = FakeAuthApi(otpCode: '654321');
    await tester.pumpWidget(buildTestApp(auth: auth, profile: completedProfileApi()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'alice@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'Motdepasse123');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();

    // Pas d'erreur : l'étape suivante.
    expect(find.textContaining('application d\'authentification'), findsOneWidget);
    expect(find.text('Code de vérification'), findsOneWidget);
    expect(find.text('Email ou mot de passe incorrect.'), findsNothing);

    await tester.enterText(find.byType(TextFormField).first, '111111');
    await tester.tap(find.text('Vérifier'));
    await tester.pumpAndSettle();
    expect(find.text('Code de vérification incorrect.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '654321');
    await tester.tap(find.text('Vérifier'));
    await tester.pumpAndSettle();
    expect(auth.otps, [null, '111111', '654321']);
    expect(find.byType(NavigationBar), findsOneWidget); // connecté
  });

  testWidgets('trop de tentatives : le délai est affiché', (tester) async {
    _tall(tester);
    final auth = FakeAuthApi(
      loginError: const ApiException(statusCode: 429, code: 'TOO_MANY_ATTEMPTS', retryAfter: Duration(minutes: 15)),
    );
    await tester.pumpWidget(buildTestApp(auth: auth, profile: FakeProfileApi()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'alice@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'Motdepasse123');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Trop de tentatives. Réessayez dans 15 min.'), findsOneWidget);
  });

  testWidgets('activer : la clé, puis un premier code', (tester) async {
    final api = FakeTwoFactorApi();
    await _openTwoFactor(tester, api);
    expect(find.text('Désactivée'), findsOneWidget);
    await tester.tap(find.text('Configurer'));
    await tester.pumpAndSettle();
    expect(api.setupCalls, 1);
    expect(find.text('JBSW Y3DP EHPK 3PXP JBSW Y3DP EHPK 3PXP'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '000000');
    await tester.tap(find.text('Activer'));
    await tester.pumpAndSettle();
    expect(find.text('Code de vérification incorrect.'), findsOneWidget);
    expect(api.enabled, isFalse);

    await tester.enterText(find.byType(TextFormField), '123456');
    await tester.tap(find.text('Activer'));
    await tester.pumpAndSettle();
    expect(api.enabled, isTrue);
    expect(find.text('Double authentification activée'), findsOneWidget);
    expect(find.text('Activée'), findsOneWidget);
  });

  testWidgets('désactiver demande un code', (tester) async {
    final api = FakeTwoFactorApi(enabled: true);
    await _openTwoFactor(tester, api);
    await tester.tap(find.text('Désactiver'));
    await tester.pumpAndSettle();
    expect(find.text('Saisissez les 6 chiffres'), findsWidgets);
    expect(api.codes, isEmpty);

    await tester.enterText(find.byType(TextFormField), '123456');
    await tester.tap(find.text('Désactiver'));
    await tester.pumpAndSettle();
    expect(api.enabled, isFalse);
    expect(find.text('Double authentification désactivée'), findsOneWidget);
  });

  testWidgets('administration : si la double authentification est exigée, on y mène', (tester) async {
    _tall(tester);
    final admin = FakeAdminApi()..statsError = const ApiException(statusCode: 403, code: 'ADMIN_2FA_REQUIRED');
    final twoFactor = FakeTwoFactorApi(required: true);
    await tester.pumpWidget(buildTestApp(
      auth: FakeAuthApi(role: 'ADMIN'),
      profile: completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      admin: admin,
      twoFactor: twoFactor,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Plus')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Administration'));
    await tester.pumpAndSettle();
    expect(find.textContaining('exige la double authentification'), findsOneWidget);

    await tester.tap(find.text('Activer la double authentification'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Obligatoire pour les administrateurs'), findsOneWidget);
    await tester.tap(find.text('Configurer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '123456');
    await tester.tap(find.text('Activer'));
    await tester.pumpAndSettle();

    admin.statsError = null; // le serveur ouvre l'accès
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Comptes'), findsOneWidget);
  });
}
