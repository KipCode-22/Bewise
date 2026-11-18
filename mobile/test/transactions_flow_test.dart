import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/shared/models/flow_type.dart';
import 'package:bewise/shared/widgets/field_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

/// Démarre l'application avec une session ouverte et un profil complet : on arrive sur l'accueil.
Future<void> _pumpHome(WidgetTester tester, FakeTransactionsApi transactions) async {
  _useTallScreen(tester);
  await tester.pumpWidget(
    buildTestApp(
      auth: FakeAuthApi(),
      profile: completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      transactions: transactions,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('l\'accueil affiche le solde calculé par le serveur et les dernières opérations', (tester) async {
    final api = FakeTransactionsApi(
      items: [fakeExpense()],
      balance: fakeBalance(balance: '147500.00', expense: '2500.00'),
    );
    await _pumpHome(tester, api);

    expect(find.text('Solde actuel'), findsOneWidget);
    expect(find.textContaining('147'), findsOneWidget); // 147 500 FCFA, calculé par le serveur
    expect(find.text('Dernières opérations'), findsOneWidget);
    expect(find.text('Riz et poisson'), findsOneWidget);
  });

  testWidgets('ajouter une dépense envoie les bons champs et une clé d\'idempotence', (tester) async {
    final api = FakeTransactionsApi();
    await _pumpHome(tester, api);

    await tester.tap(find.byTooltip('Ajouter'));
    await tester.pumpAndSettle();
    expect(find.text('Que voulez-vous ajouter ?'), findsOneWidget);

    await tester.tap(find.text('Une dépense'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle dépense'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '2500');
    await tester.tap(find.byKey(FieldKeys.category));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alimentation'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(api.created, hasLength(1));
    final body = api.created.single;
    expect(body['type'], 'EXPENSE');
    expect(body['amount'], '2500');
    expect(body['category_id'], 'c-food');
    expect(api.createKeys.single.length, 32);
    expect(find.text('Nouvelle dépense'), findsNothing); // retour à l'accueil
  });

  testWidgets('une dépense sans catégorie est refusée par le formulaire', (tester) async {
    final api = FakeTransactionsApi();
    await _pumpHome(tester, api);

    await tester.tap(find.byTooltip('Ajouter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Une dépense'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, '2500');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(find.text('Choisissez une catégorie'), findsOneWidget);
    expect(api.created, isEmpty);
  });

  testWidgets('un montant à zéro est refusé', (tester) async {
    final api = FakeTransactionsApi();
    await _pumpHome(tester, api);

    await tester.tap(find.byTooltip('Ajouter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Un revenu'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, '0');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(find.text('Saisissez un montant supérieur à 0'), findsOneWidget);
    expect(api.created, isEmpty);
  });

  testWidgets('l\'historique interroge le serveur quand on filtre', (tester) async {
    final api = FakeTransactionsApi(items: [fakeExpense()]);
    await _pumpHome(tester, api);

    await tester.tap(find.text('Tout voir'));
    await tester.pumpAndSettle();
    expect(find.text('Opérations'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Dépenses'));
    await tester.pumpAndSettle();

    expect(api.lastFilter?.type, FlowType.expense);
  });

  testWidgets('supprimer une opération demande confirmation puis l\'efface', (tester) async {
    final api = FakeTransactionsApi(items: [fakeExpense()]);
    await _pumpHome(tester, api);

    await tester.tap(find.text('Riz et poisson'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier la dépense'), findsOneWidget);

    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer cette opération ?'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Supprimer')));
    await tester.pumpAndSettle();

    expect(api.deletedIds, ['tx-1']);
    expect(find.text('Modifier la dépense'), findsNothing);
  });
}
