import 'package:bewise/core/l10n/app_strings.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/features/goals/data/savings_goal.dart';
import 'package:bewise/features/goals/presentation/contribute_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

Future<void> _pump(WidgetTester tester, {FakeGoalsApi? goals, FakeDashboardApi? dashboard}) async {
  _useTallScreen(tester);
  await tester.pumpWidget(
    buildTestApp(
      auth: FakeAuthApi(),
      profile: completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      goals: goals,
      dashboard: dashboard,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  await tester.pumpAndSettle();
}

Future<void> _openGoals(WidgetTester tester) async {
  await _openTab(tester, 'Plus');
  await tester.tap(find.text("Objectifs d'épargne"));
  await tester.pumpAndSettle();
}

Future<void> _openGoal(WidgetTester tester, String name) async {
  await _openGoals(tester);
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

Finder _moneyText(String prefix) => find.byWidgetPredicate(
      (widget) => widget is Text && (widget.data ?? '').startsWith(prefix) && (widget.data ?? '').endsWith('FCFA'),
    );

void main() {
  group('lecture des réponses du serveur', () {
    test('un objectif de la liste n\'a pas d\'historique, ses montants restent du texte', () {
      final goal = SavingsGoal.fromJson({
        'id': 'g1',
        'name': 'Ordinateur',
        'target_amount': '300000.00',
        'deadline': '2027-01-15',
        'priority': 'HIGH',
        'status': 'ACTIVE',
        'description': null,
        'saved_amount': '30000.00',
        'remaining_amount': '270000.00',
        'progress_pct': 10.0,
        'state': 'IN_PROGRESS',
        'days_left': 60,
        'weekly_effort': '30000',
        'monthly_effort': '135000',
      });
      expect(goal.savedAmount, '30000.00');
      expect(goal.priority, GoalPriority.high);
      expect(goal.state, GoalState.inProgress);
      expect(goal.isArchived, isFalse);
      expect(goal.hasSavedMoney, isTrue);
      expect(goal.weeklyEffort, '30000');
      expect(goal.contributions, isEmpty);
    });

    test('le détail contient l\'historique, sans effort quand l\'objectif est atteint', () {
      final goal = SavingsGoal.fromJson({
        'id': 'g1',
        'name': 'Voyage',
        'target_amount': '100000.00',
        'deadline': null,
        'priority': 'LOW',
        'status': 'ARCHIVED',
        'description': 'Vacances',
        'saved_amount': '100000.00',
        'remaining_amount': '0.00',
        'progress_pct': 100.0,
        'state': 'REACHED',
        'days_left': null,
        'weekly_effort': null,
        'monthly_effort': null,
        'contributions': [
          {
            'id': 'c1',
            'kind': 'WITHDRAW',
            'amount': '5000.00',
            'contributed_on': '2026-11-10',
            'note': 'Billet',
            'created_at': '2026-11-10T10:00:00Z',
          },
        ],
      });
      expect(goal.isArchived, isTrue);
      expect(goal.state, GoalState.reached);
      expect(goal.weeklyEffort, isNull);
      expect(goal.contributions.single.kind, ContributionKind.withdraw);
      expect(goal.contributions.single.note, 'Billet');
    });

    test('valeurs inconnues : repli sur des valeurs sûres', () {
      expect(GoalPriority.fromApi('???'), GoalPriority.medium);
      expect(GoalState.fromApi('???'), GoalState.inProgress);
      expect(ContributionKind.fromApi('???'), ContributionKind.add);
    });
  });

  testWidgets('sans objectif, un message explique à quoi ils servent', (tester) async {
    await _pump(tester);
    await _openGoals(tester);
    expect(find.text("Aucun objectif pour l'instant"), findsOneWidget);
  });

  testWidgets('la liste montre la progression, les objectifs atteints, en retard et archivés', (tester) async {
    final api = FakeGoalsApi(
      goals: [
        fakeGoal(id: 'a', name: 'Ordinateur', saved: '100000.00'),
        fakeGoal(id: 'b', name: 'Voyage', target: '100000.00', saved: '100000.00', state: GoalState.reached),
        fakeGoal(id: 'c', name: 'Scolarité', saved: '20000.00', state: GoalState.overdue),
        fakeGoal(id: 'd', name: 'Ancien', archived: true),
      ],
    );
    await _pump(tester, goals: api);
    await _openGoals(tester);

    for (final name in ['Ordinateur', 'Voyage', 'Scolarité', 'Ancien']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('Objectif atteint'), findsWidgets);
    expect(find.text('Échéance dépassée'), findsWidgets);
    expect(find.text('Archivés'), findsOneWidget);
  });

  testWidgets('créer un objectif envoie les bons champs', (tester) async {
    final api = FakeGoalsApi();
    await _pump(tester, goals: api);
    await _openGoals(tester);

    await tester.tap(find.text('Nouvel objectif'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'Ordinateur');
    await tester.enterText(find.byType(TextFormField).at(1), '300000');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Haute'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(api.created, hasLength(1));
    final body = api.created.single;
    expect(body['name'], 'Ordinateur');
    expect(body['target_amount'], '300000');
    expect(body['priority'], 'HIGH');
    expect(body.containsKey('deadline'), isFalse); // l'échéance est facultative
    expect(find.text('Ordinateur'), findsOneWidget); // retour à la liste
  });

  testWidgets('un objectif sans nom ou sans montant est refusé par le formulaire', (tester) async {
    final api = FakeGoalsApi();
    await _pump(tester, goals: api);
    await _openGoals(tester);

    await tester.tap(find.text('Nouvel objectif'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(find.text("Donnez un nom à l'objectif."), findsOneWidget);
    expect(api.created, isEmpty);
  });

  testWidgets('mettre de l\'argent de côté envoie une clé d\'idempotence et recharge le budget', (tester) async {
    final api = FakeGoalsApi(goals: [fakeGoal()]);
    final dashboard = FakeDashboardApi();
    await _pump(tester, goals: api, dashboard: dashboard);
    final before = dashboard.requestedMonths.length;

    await _openGoal(tester, 'Ordinateur');
    await tester.tap(find.widgetWithText(FilledButton, 'Mettre de côté'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '20000');
    await tester.tap(find.descendant(of: find.byType(ContributeSheet), matching: find.text('Mettre de côté')));
    await tester.pumpAndSettle();

    expect(api.calls, hasLength(1));
    final call = api.calls.single;
    expect(call.kind, ContributionKind.add);
    expect(call.amount, '20000');
    expect(call.idempotencyKey.length, 32);
    expect(call.contributedOn, isNull); // aujourd'hui : le serveur prend la date du jour
    expect(find.text('Mise de côté'), findsOneWidget); // l'historique s'est rempli

    // Les sommes mises de côté changent le budget du jour : il est recalculé au retour sur l'Accueil.
    await _openTab(tester, 'Accueil');
    expect(dashboard.requestedMonths.length, greaterThan(before));
  });

  testWidgets('on ne peut pas retirer plus que la somme mise de côté', (tester) async {
    final api = FakeGoalsApi(goals: [fakeGoal(saved: '10000.00')]);
    await _pump(tester, goals: api);
    await _openGoal(tester, 'Ordinateur');

    await tester.tap(find.widgetWithText(OutlinedButton, 'Retirer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '20000');
    await tester.tap(find.descendant(of: find.byType(ContributeSheet), matching: find.text('Retirer')));
    await tester.pumpAndSettle();

    expect(find.text(const AppStrings(Locale('fr')).withdrawTooMuch), findsOneWidget);
    expect(api.calls, isEmpty);
  });

  testWidgets('sans rien de côté, le retrait est désactivé', (tester) async {
    await _pump(tester, goals: FakeGoalsApi(goals: [fakeGoal()]));
    await _openGoal(tester, 'Ordinateur');

    final withdraw = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Retirer'));
    expect(withdraw.onPressed, isNull);
  });

  testWidgets('archiver explique la libération de l\'argent, puis désactive les mises de côté', (tester) async {
    final api = FakeGoalsApi(goals: [fakeGoal(saved: '50000.00')]);
    await _pump(tester, goals: api);
    await _openGoal(tester, 'Ordinateur');

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Archiver l'objectif"));
    await tester.pumpAndSettle();
    expect(find.text('Archiver cet objectif ?'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text("Archiver l'objectif")));
    await tester.pumpAndSettle();

    expect(api.updates.single, {'id': 'g-1', 'status': 'ARCHIVED'});
    expect(find.text('Archivé'), findsOneWidget);
    final setAside = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Mettre de côté'));
    expect(setAside.onPressed, isNull);
  });

  testWidgets('supprimer un objectif demande confirmation puis revient à la liste', (tester) async {
    final api = FakeGoalsApi(goals: [fakeGoal()]);
    await _pump(tester, goals: api);
    await _openGoal(tester, 'Ordinateur');

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Supprimer')));
    await tester.pumpAndSettle();

    expect(api.deletedIds, ['g-1']);
    expect(find.text("Aucun objectif pour l'instant"), findsOneWidget);
  });

  testWidgets('le budget montre les sommes mises de côté et mène aux objectifs', (tester) async {
    await _pump(tester, dashboard: FakeDashboardApi(reserved: '20000.00'));

    expect(find.textContaining('Mis de côté pour vos objectifs'), findsOneWidget); // carte du budget, sur l'Accueil

    await _openTab(tester, 'Budget');
    expect(_moneyText('20'), findsOneWidget); // 20 000 FCFA dans le détail du calcul

    await tester.tap(find.text('Gérer mes objectifs'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AppBar), matching: find.text("Objectifs d'épargne")), findsOneWidget);
  });
}
