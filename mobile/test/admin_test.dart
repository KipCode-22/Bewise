import 'package:bewise/core/l10n/app_strings.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/features/admin/data/admin_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

Future<void> _openAdmin(WidgetTester tester, {FakeAdminApi? admin, String role = 'ADMIN'}) async {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(buildTestApp(
    auth: FakeAuthApi(role: role),
    profile: completedProfileApi(),
    storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
    admin: admin,
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Plus')));
  await tester.pumpAndSettle();
  if (role == 'ADMIN') {
    await tester.tap(find.text('Administration'));
    await tester.pumpAndSettle();
  }
}

Future<void> _tab(WidgetTester tester, String label) async {
  // La barre d'onglets défile : on amène l'onglet à l'écran avant de le toucher.
  final tab = find.descendant(of: find.byType(TabBar), matching: find.text(label));
  await tester.ensureVisible(tab);
  await tester.pumpAndSettle();
  await tester.tap(tab);
  await tester.pumpAndSettle();
}

void main() {
  test('lecture des statistiques et des comptes', () {
    final user = AdminUser.fromJson({
      'id': 'u',
      'email': 'a@b.c',
      'role': 'ADMIN',
      'is_active': true,
      'created_at': '2026-11-01T10:00:00Z',
      'last_login_at': null,
    });
    expect(user.isAdmin, isTrue);
    expect(user.lastLoginAt, isNull);
    final fr = AppStrings(const Locale('fr'));
    expect(fr.auditActionLabel('ADMIN_SUPPORT_ACCESS'), 'Accès support à un compte');
    expect(fr.settingLabel('charge_due_soon_days'), contains('charge bientôt due'));
  });

  testWidgets('un utilisateur ordinaire ne voit pas l\'administration', (tester) async {
    await _openAdmin(tester, role: 'USER');
    expect(find.text('Administration'), findsNothing);
  });

  testWidgets('vue globale : des nombres agrégés et le rappel de confidentialité', (tester) async {
    await _openAdmin(tester);
    expect(find.textContaining('Les données financières des utilisateurs restent privées'), findsOneWidget);
    expect(find.text('Comptes'), findsOneWidget);
    expect(find.text('Suspendus'), findsOneWidget);
    expect(find.text('Inscriptions par mois'), findsOneWidget);
    expect(find.text('120'), findsOneWidget); // opérations : un nombre, jamais un montant
  });

  testWidgets('vue globale : utilisateurs connectés maintenant, activité, sécurité, situations', (tester) async {
    await _openAdmin(tester);
    expect(find.text('Connectés maintenant'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('Actifs (24 h)'), findsOneWidget);
    expect(find.text('Appareils connectés'), findsOneWidget);
    expect(find.text('44'), findsOneWidget);
    expect(find.text('Sécurité (dernières 24 h)'), findsOneWidget);
    expect(find.text('Échecs de connexion'), findsOneWidget);
    expect(find.text('Situation des utilisateurs'), findsOneWidget);
    expect(find.text('Étudiant(e)'), findsOneWidget);
    expect(find.text('Pas encore renseignée'), findsOneWidget);
  });

  testWidgets('utilisateurs : qui est en ligne', (tester) async {
    await _openAdmin(tester);
    await _tab(tester, 'Utilisateurs');
    expect(find.text('En ligne'), findsOneWidget); // alice
  });

  testWidgets('suspendre un compte demande confirmation', (tester) async {
    final admin = FakeAdminApi();
    await _openAdmin(tester, admin: admin);
    await _tab(tester, 'Utilisateurs');
    expect(find.text('alice@example.com'), findsOneWidget);
    expect(find.text('Suspendu'), findsOneWidget); // bob

    await tester.tap(find.text('Suspendre').first);
    await tester.pumpAndSettle();
    expect(find.text('Suspendre ce compte ?'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Suspendre')));
    await tester.pumpAndSettle();
    expect(admin.statusChanges.single, ('u-1', false));
    expect(find.text('Statut mis à jour'), findsOneWidget);
  });

  testWidgets('l\'accès support exige un motif et ne montre aucun montant', (tester) async {
    final admin = FakeAdminApi();
    await _openAdmin(tester, admin: admin);
    await _tab(tester, 'Utilisateurs');

    await tester.tap(find.text('Accès support').first);
    await tester.pumpAndSettle();
    expect(find.text('Pourquoi accéder à ce compte ?'), findsOneWidget);
    expect(find.textContaining('Vous ne verrez aucun montant'), findsOneWidget);
    await tester.tap(find.text('Accéder'));
    await tester.pumpAndSettle();
    expect(find.textContaining('10 caractères minimum'), findsWidgets);
    expect(admin.supportRequests, isEmpty);

    await tester.enterText(find.byType(TextFormField).last, 'Ticket 42 : opérations invisibles');
    await tester.tap(find.text('Accéder'));
    await tester.pumpAndSettle();
    expect(admin.supportRequests.single, ('u-1', 'Ticket 42 : opérations invisibles'));
    expect(find.textContaining('Opérations : 42'), findsOneWidget);
  });

  testWidgets('catégories communes : ajouter et désactiver', (tester) async {
    final admin = FakeAdminApi();
    await _openAdmin(tester, admin: admin);
    await _tab(tester, 'Catégories');
    expect(find.text('Alimentation'), findsOneWidget);

    await tester.tap(find.text('Ajouter une catégorie'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'Cotisations');
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Enregistrer')));
    await tester.pumpAndSettle();
    expect(admin.createdCategories.single, ('Cotisations', 'EXPENSE'));

    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Désactiver'));
    await tester.pumpAndSettle();
    expect(admin.categoryUpdates.single.$1, 'c-food');
    expect(admin.categoryUpdates.single.$2, {'is_active': false});
  });

  testWidgets('paramètres : chaque changement est envoyé au serveur', (tester) async {
    final admin = FakeAdminApi();
    await _openAdmin(tester, admin: admin);
    await _tab(tester, 'Paramètres');
    expect(find.textContaining('charge bientôt due'), findsOneWidget);
    expect(find.text('Entre 1 et 14'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.pumpAndSettle();
    expect(admin.settingsUpdates.single, {'charge_due_soon_days': 4});
    expect(find.text('Paramètres enregistrés'), findsOneWidget);
  });

  testWidgets('journal : les actions sensibles et leur motif', (tester) async {
    final admin = FakeAdminApi();
    await _openAdmin(tester, admin: admin);
    await _tab(tester, 'Journal');
    expect(find.text('Accès support à un compte'), findsOneWidget);
    expect(find.textContaining('Motif : Ticket 42'), findsOneWidget);
    expect(find.text('Connexion'), findsOneWidget);
  });
}
