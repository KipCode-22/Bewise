import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/features/profile/data/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

/// Démarre avec une session ouverte et un profil complet : on arrive sur l'onglet Accueil.
Future<void> _pump(
  WidgetTester tester, {
  FakeAuthApi? auth,
  FakeProfileApi? profile,
  FakeCategoriesApi? categories,
}) async {
  _useTallScreen(tester);
  await tester.pumpWidget(
    buildTestApp(
      auth: auth ?? FakeAuthApi(),
      profile: profile ?? completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      categories: categories,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  await tester.pumpAndSettle();
}

Future<void> _openFromMore(WidgetTester tester, String label) async {
  await _openTab(tester, 'Plus');
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('la barre du bas propose les quatre onglets', (tester) async {
    await _pump(tester);

    final bar = find.byType(NavigationBar);
    expect(bar, findsOneWidget);
    for (final label in ['Accueil', 'Transactions', 'Budget', 'Plus']) {
      expect(find.descendant(of: bar, matching: find.text(label)), findsOneWidget);
    }
  });

  testWidgets('le bouton « Ajouter » n\'apparaît que sur Accueil et Transactions', (tester) async {
    await _pump(tester);
    final fab = find.byType(FloatingActionButton);

    expect(fab, findsOneWidget); // Accueil

    await _openTab(tester, 'Transactions');
    expect(fab, findsOneWidget);

    await _openTab(tester, 'Budget');
    expect(fab, findsNothing);

    await _openTab(tester, 'Plus');
    expect(fab, findsNothing);
  });

  testWidgets('chaque onglet garde son état quand on en change', (tester) async {
    await _pump(tester);

    await _openTab(tester, 'Transactions');
    await tester.enterText(find.byType(TextField).first, 'riz');
    await tester.pumpAndSettle();

    await _openTab(tester, 'Accueil');
    expect(find.text('Bonjour, Alice'), findsOneWidget);

    await _openTab(tester, 'Transactions');
    expect(find.text('riz'), findsOneWidget); // la recherche saisie est toujours là
  });

  testWidgets('l\'onglet Budget explique le calcul du budget du jour', (tester) async {
    await _pump(tester);
    await _openTab(tester, 'Budget');

    expect(find.text('Comment est-il calculé ?'), findsOneWidget);
    expect(find.text('Budget du jour (estimation)'), findsOneWidget);
  });

  group('accueil : nom affiché', () {
    testWidgets('sans nom choisi, on affiche la partie de l\'email avant le @', (tester) async {
      await _pump(tester);
      expect(find.text('Bonjour, Alice'), findsOneWidget);
    });

    testWidgets('avec un nom choisi, on affiche ce nom', (tester) async {
      final profile = completedProfileApi()
        ..profile = Profile(
          displayName: 'Aïcha',
          situation: 'STUDENT',
          currency: 'XAF',
          language: 'fr',
          onboardingCompleted: true,
          openingBalance: '150000.00',
          openingBalanceDate: DateTime(2026, 11, 1),
        );
      await _pump(tester, profile: profile);
      expect(find.text('Bonjour, Aïcha'), findsOneWidget);
    });
  });

  group('onglet Plus', () {
    testWidgets('liste les entrées prévues et cache Administration à un utilisateur', (tester) async {
      await _pump(tester);
      await _openTab(tester, 'Plus');

      for (final label in [
        'Profil et paramètres',
        'Portefeuilles',
        'Catégories',
        'Charges récurrentes',
        "Objectifs d'épargne",
        'Simulateur',
        'Se déconnecter',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Administration'), findsNothing);
    });

    testWidgets('l\'entrée Administration apparaît pour un ADMIN', (tester) async {
      await _pump(tester, auth: FakeAuthApi(role: 'ADMIN'));
      await _openTab(tester, 'Plus');
      expect(find.text('Administration'), findsOneWidget);

      await tester.tap(find.text('Administration'));
      await tester.pumpAndSettle();
      expect(find.text('Bientôt disponible'), findsOneWidget);
    });

    testWidgets('un écran pas encore prêt annonce son arrivée et permet de revenir', (tester) async {
      await _pump(tester);
      await _openFromMore(tester, 'Charges récurrentes');
      expect(find.text('Bientôt disponible'), findsOneWidget);

      // await tester.pageBack(); permet de rechercher un bouton de retour Cupertino.
 // find.byTooltip('Back') recherche la flèche de retour Material par son infobulle (avec la configuration anglaise par défaut).
 // tap() simule un clic réel sur cette flèche.

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Profil et paramètres'), findsOneWidget);
    });

    testWidgets('la déconnexion demande confirmation et peut être annulée', (tester) async {
      await _pump(tester);
      await _openTab(tester, 'Plus');

      await tester.tap(find.text('Se déconnecter'));
      await tester.pumpAndSettle();
      expect(find.text('Se déconnecter ?'), findsOneWidget);

      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Annuler')));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Profil et paramètres'), findsOneWidget); // toujours connecté
    });

    testWidgets('le profil enregistre le nom, qui s\'affiche ensuite sur l\'accueil', (tester) async {
      final profile = completedProfileApi();
      await _pump(tester, profile: profile);
      await _openFromMore(tester, 'Profil et paramètres');

      await tester.enterText(find.byType(TextFormField).first, '  Aïcha  ');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(profile.lastUpdate, {'display_name': 'Aïcha'}); // espaces retirés avant l'envoi

      await _openTab(tester, 'Accueil');
      expect(find.text('Bonjour, Aïcha'), findsOneWidget);
    });

    testWidgets('les catégories communes sont verrouillées et on peut ajouter une catégorie', (tester) async {
      final categories = FakeCategoriesApi();
      await _pump(tester, categories: categories);
      await _openFromMore(tester, 'Catégories');

      expect(find.text('Alimentation'), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsNothing); // communes : aucune action possible

      await tester.tap(find.text('Ajouter une catégorie'));
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle catégorie'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'Coiffure');
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Enregistrer')));
      await tester.pumpAndSettle();

      expect(categories.createdNames, ['Coiffure']);
      expect(find.text('Coiffure'), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsOneWidget); // seule la catégorie personnelle a un menu
    });
  });
}
