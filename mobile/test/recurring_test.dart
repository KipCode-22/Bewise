import 'package:bewise/core/l10n/app_strings.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/core/utils/formatters.dart';
import 'package:bewise/features/recurring/data/recurring_charge.dart';
import 'package:bewise/shared/widgets/field_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

Future<void> _pump(
  WidgetTester tester, {
  FakeRecurringApi? recurring,
  FakeDashboardApi? dashboard,
}) async {
  _useTallScreen(tester);
  await tester.pumpWidget(
    buildTestApp(
      auth: FakeAuthApi(),
      profile: completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      recurring: recurring,
      dashboard: dashboard,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  await tester.pumpAndSettle();
}

Future<void> _openCharges(WidgetTester tester) async {
  await _openTab(tester, 'Plus');
  await tester.tap(find.text('Charges récurrentes'));
  await tester.pumpAndSettle();
}

/// Ouvre la feuille d'actions d'une charge en touchant son nom.
Future<void> _openActions(WidgetTester tester, String name) async {
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

Finder _moneyText(String prefix) => find.byWidgetPredicate(
      (widget) => widget is Text && (widget.data ?? '').startsWith(prefix) && (widget.data ?? '').endsWith('FCFA'),
    );

void main() {
  group('statut d\'une échéance', () {
    final now = DateTime(2026, 11, 16);

    RecurringCharge chargeDue(int daysFromNow, {bool active = true}) => RecurringCharge(
          id: 'x',
          name: 'Charge',
          amount: '1000.00',
          frequency: ChargeFrequency.monthly,
          nextDueDate: DateTime(now.year, now.month, now.day + daysFromNow),
          isActive: active,
        );

    test('en retard, aujourd\'hui, bientôt, plus tard, suspendue', () {
      expect(chargeDue(-3).dueState(now), DueState.overdue);
      expect(chargeDue(0).dueState(now), DueState.today);
      expect(chargeDue(7).dueState(now), DueState.soon);
      expect(chargeDue(8).dueState(now), DueState.later);
      expect(chargeDue(2, active: false).dueState(now), DueState.paused);
    });

    test('le nombre de jours ne dépend pas de l\'heure de la journée', () {
      final charge = chargeDue(4);
      expect(charge.daysUntilDue(DateTime(2026, 11, 16, 23, 59)), 4);
      expect(charge.daysUntilDue(DateTime(2026, 11, 16, 0, 1)), 4);
    });
  });

  test('lecture d\'une charge renvoyée par le serveur', () {
    final charge = RecurringCharge.fromJson({
      'id': 'a',
      'name': 'Loyer',
      'amount': '50000.00',
      'frequency': 'QUARTERLY',
      'next_due_date': '2026-12-01',
      'category': {'id': 'c1', 'code': 'housing', 'name': 'Logement et loyer', 'is_common': true},
      'description': null,
      'is_active': true,
    });
    expect(charge.amount, '50000.00'); // le montant reste du texte
    expect(charge.frequency, ChargeFrequency.quarterly);
    expect(charge.category?.code, 'housing');
    expect(ChargeFrequency.fromApi('inconnue'), ChargeFrequency.monthly);
  });

  test('textes d\'échéance au singulier et au pluriel, dans les deux langues', () {
    const fr = AppStrings(Locale('fr'));
    const en = AppStrings(Locale('en'));
    expect(fr.dueOverdue(1), "En retard d'un jour");
    expect(fr.dueOverdue(3), 'En retard de 3 jours');
    expect(fr.dueInDays(1), 'Demain');
    expect(en.dueInDays(2), 'In 2 days');
    expect(fr.frequencyLabel('QUARTERLY'), 'Chaque trimestre');
    expect(en.frequencyLabel('YEARLY'), 'Every year');
  });

  testWidgets('la liste trie les charges, signale les retards et sépare les suspendues', (tester) async {
    final api = FakeRecurringApi(
      charges: [
        fakeCharge(id: 'a', name: 'Loyer', dueInDays: -3),
        fakeCharge(id: 'b', name: 'Internet', amount: '15000.00', dueInDays: 2),
        fakeCharge(id: 'c', name: 'Netflix', amount: '5000.00', dueInDays: 9, active: false),
      ],
    );
    await _pump(tester, recurring: api);
    await _openCharges(tester);

    expect(find.text('Loyer'), findsOneWidget);
    expect(find.text('En retard de 3 jours'), findsOneWidget);
    expect(find.text('Internet'), findsOneWidget);
    expect(find.text('Dans 2 jours'), findsOneWidget);
    expect(find.text('Suspendues'), findsOneWidget);
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('Suspendue'), findsOneWidget);
  });

  testWidgets('sans charge, un message explique à quoi elles servent', (tester) async {
    await _pump(tester);
    await _openCharges(tester);
    expect(find.text('Aucune charge enregistrée'), findsOneWidget);
  });

  testWidgets('ajouter une charge envoie les bons champs', (tester) async {
    final api = FakeRecurringApi();
    await _pump(tester, recurring: api);
    await _openCharges(tester);

    await tester.tap(find.text('Ajouter une charge'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle charge'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'Loyer');
    await tester.enterText(find.byType(TextFormField).at(1), '50000');
    await tester.tap(find.byKey(FieldKeys.category));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transport'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(api.created, hasLength(1));
    final body = api.created.single;
    expect(body['name'], 'Loyer');
    expect(body['amount'], '50000');
    expect(body['frequency'], 'MONTHLY'); // fréquence proposée par défaut
    expect(body['category_id'], 'c-transport');
    expect(body['next_due_date'], toIsoDate(today()));
    expect(find.text('Nouvelle charge'), findsNothing); // retour à la liste
    expect(find.text('Loyer'), findsOneWidget);
  });

  testWidgets('une charge sans catégorie ou sans nom est refusée par le formulaire', (tester) async {
    final api = FakeRecurringApi();
    await _pump(tester, recurring: api);
    await _openCharges(tester);

    await tester.tap(find.text('Ajouter une charge'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(find.text('Donnez un nom à la charge.'), findsOneWidget);
    expect(find.text('Choisissez une catégorie'), findsOneWidget);
    expect(api.created, isEmpty);
  });

  testWidgets('payer une échéance désigne cette échéance et recharge les chiffres', (tester) async {
    final api = FakeRecurringApi(charges: [fakeCharge(dueInDays: -1)]);
    final dashboard = FakeDashboardApi();
    await _pump(tester, recurring: api, dashboard: dashboard);
    final before = dashboard.requestedMonths.length;
    final dueDate = api.charges.single.nextDueDate;

    await _openCharges(tester);
    await _openActions(tester, 'Loyer');
    await tester.tap(find.text('Marquer comme payée'));
    await tester.pumpAndSettle();
    expect(find.text('Payer « Loyer »'), findsOneWidget);

    await tester.tap(find.text('Payer'));
    await tester.pumpAndSettle();

    expect(api.paid, hasLength(1));
    expect(api.paid.single.id, 'ch-1');
    expect(api.paid.single.occurrence, dueDate); // l'échéance traitée est nommée : pas de doublon possible
    expect(api.paid.single.amount, isNull); // montant inchangé : le serveur prend celui de la charge
    expect(api.paid.single.paidOn, isNull); // payée aujourd'hui

    // Pendant le paiement, l'Accueil est masqué (on est dans l'onglet Plus) : Riverpod met alors en pause ses
    // données et ne les recharge qu'au retour. On vérifie donc le rechargement en revenant sur l'Accueil.
    await _openTab(tester, 'Accueil');
    expect(dashboard.requestedMonths.length, greaterThan(before)); // le budget du jour a été recalculé
  });

  testWidgets('on peut payer un autre montant que celui prévu', (tester) async {
    final api = FakeRecurringApi(charges: [fakeCharge()]);
    await _pump(tester, recurring: api);
    await _openCharges(tester);
    await _openActions(tester, 'Loyer');
    await tester.tap(find.text('Marquer comme payée'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, '52000');
    await tester.tap(find.text('Payer'));
    await tester.pumpAndSettle();

    expect(api.paid.single.amount, '52000');
  });

  testWidgets('passer une échéance demande confirmation', (tester) async {
    final api = FakeRecurringApi(charges: [fakeCharge()]);
    await _pump(tester, recurring: api);
    await _openCharges(tester);
    await _openActions(tester, 'Loyer');

    await tester.tap(find.text('Passer cette échéance'));
    await tester.pumpAndSettle();
    expect(find.text('Passer cette échéance ?'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Annuler')));
    await tester.pumpAndSettle();
    expect(api.skippedIds, isEmpty);

    await _openActions(tester, 'Loyer');
    await tester.tap(find.text('Passer cette échéance'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Passer')));
    await tester.pumpAndSettle();

    expect(api.skippedIds, ['ch-1']);
  });

  testWidgets('suspendre puis supprimer une charge', (tester) async {
    final api = FakeRecurringApi(charges: [fakeCharge()]);
    await _pump(tester, recurring: api);
    await _openCharges(tester);

    await _openActions(tester, 'Loyer');
    await tester.tap(find.text('Suspendre'));
    await tester.pumpAndSettle();
    expect(api.updates.single, {'id': 'ch-1', 'is_active': false});
    expect(find.text('Suspendues'), findsOneWidget);

    await _openActions(tester, 'Loyer');
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Supprimer')));
    await tester.pumpAndSettle();

    expect(api.deletedIds, ['ch-1']);
    expect(find.text('Aucune charge enregistrée'), findsOneWidget);
  });

  testWidgets('modifier une charge n\'envoie que les champs changés', (tester) async {
    final api = FakeRecurringApi(charges: [fakeCharge()]);
    await _pump(tester, recurring: api);
    await _openCharges(tester);
    await _openActions(tester, 'Loyer');
    await tester.tap(find.text('Modifier'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier la charge'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(1), '55000');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(api.updates.single, {'id': 'ch-1', 'amount': '55000'});
  });

  testWidgets('l\'onglet Budget montre les charges déduites et mène à leur gestion', (tester) async {
    await _pump(tester);
    await _openTab(tester, 'Budget');

    expect(_moneyText('30'), findsOneWidget); // 30 000 FCFA de charges dans le détail du calcul

    await tester.tap(find.text('Gérer mes charges récurrentes'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('Charges récurrentes')), findsOneWidget);
  });

  testWidgets('l\'accueil indique les charges déduites et ce qui reste à prendre en compte', (tester) async {
    await _pump(tester);

    expect(find.textContaining('Charges déduites'), findsOneWidget);
    expect(find.textContaining('sommes à mettre de côté'), findsOneWidget);
  });
}
