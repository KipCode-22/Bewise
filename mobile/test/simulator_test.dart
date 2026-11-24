import 'package:bewise/core/l10n/app_strings.dart';
import 'package:bewise/core/network/api_exception.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/core/utils/formatters.dart';
import 'package:bewise/features/simulator/data/simulation.dart';
import 'package:bewise/shared/widgets/field_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 8000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

Future<void> _pump(WidgetTester tester, {FakeSimulatorApi? simulator, FakeGoalsApi? goals}) async {
  _useTallScreen(tester);
  await tester.pumpWidget(
    buildTestApp(
      auth: FakeAuthApi(),
      profile: completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      simulator: simulator,
      goals: goals,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Plus')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Simulateur'));
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

Future<void> _fillPurchase(WidgetTester tester, {String name = 'Téléphone', String amount = '30 000'}) async {
  await tester.enterText(find.byKey(FieldKeys.simName), name);
  await tester.enterText(find.byKey(FieldKeys.simAmount), amount);
}

Map<String, dynamic> _installmentsOption() => {
      'kind': 'INSTALLMENTS',
      'count': 3,
      'frequency': 'MONTHLY',
      'interest_rate_pct': '12.000',
      'total_cost': '30500',
      'interest': '500',
      'installment_amount': '10167',
      'goal_id': null,
      'goal_name': null,
      'goal_used': '0',
      'goal_progress_after': null,
      'immediate': fakeScenarioJson(
        assessment: 'TIGHT',
        paidAfter: '20333',
        prepare: '339',
        firstAfter: toIsoDate(today().add(const Duration(days: 30))),
        goals: [
          {'goal_id': 'g-1', 'name': 'Scolarité', 'effort_before_horizon': '30000', 'fits_before': true, 'fits_after': false},
        ],
      ),
      'deferred': fakeScenarioJson(deferred: true, assessment: 'COMFORTABLE'),
    };

void main() {
  group('lecture des réponses du serveur', () {
    test('une simulation : options, scénarios, objectifs touchés, pistes et hypothèses', () {
      final sim = PurchaseSimulation.fromJson(fakeSimulationJson(
        options: [_installmentsOption()],
        suggestions: [
          {'code': 'SPREAD', 'count': 4, 'amount': '7500'},
        ],
        essential: true,
      ));
      final option = sim.options.single;
      expect(option.kind, PayKind.installments);
      expect(option.hasInterest, isTrue);
      expect(option.immediate.assessment, Assessment.tight);
      expect(option.immediate.hasLaterPayment, isTrue);
      expect(option.immediate.brokenGoals.single.name, 'Scolarité');
      expect(option.deferred.deferred, isTrue);
      expect(sim.essential, isTrue);
      expect(sim.baseline.perDay, '7000');
      expect(sim.suggestions.single.count, 4);
      expect(sim.hypotheses.first.kind, 'money');
    });

    test('appréciations et hypothèses rédigées dans les deux langues, sans jugement', () {
      final fr = AppStrings(const Locale('fr'));
      final en = AppStrings(const Locale('en'));
      expect(fr.assessmentLabel('TO_PLAN'), 'À prévoir');
      expect(en.assessmentLabel('IMPOSSIBLE'), 'Not possible');
      expect(fr.assessmentExplain('TO_PLAN'), contains('organisez-le'));
      expect(fr.hypothesisText('HORIZON_30_DAYS', '3 décembre'), contains('30 jours'));
      expect(en.hypothesisText('EXPECTED_INCOME_NOT_COUNTED', '5,000'), contains('not counted'));
      expect(fr.payOptionTitle('INSTALLMENTS', 3, '12 %', null), 'En 3 fois à 12 %');
      expect(en.payOptionTitle('GOAL', 1, null, 'Moto'), 'From “Moto”');
    });
  });

  group('« Et si j\'achète ? »', () {
    testWidgets('l\'écran remplace « Bientôt » et refuse un formulaire incomplet', (tester) async {
      final simulator = FakeSimulatorApi();
      await _pump(tester, simulator: simulator);

      expect(find.text("Et si j'achète ?"), findsOneWidget);
      expect(find.text("Scénario d'économie"), findsOneWidget);
      expect(find.text('Bientôt disponible'), findsNothing);
      await _tapText(tester, 'Simuler');
      expect(find.text("Donnez un nom à l'achat."), findsOneWidget);
      expect(simulator.purchaseRequests, isEmpty);
    });

    testWidgets('un achat comptant : demande minimale, puis avant / après et hypothèses', (tester) async {
      final simulator = FakeSimulatorApi();
      await _pump(tester, simulator: simulator);
      await _fillPurchase(tester);
      await _tapText(tester, 'Simuler');

      expect(simulator.purchaseRequests.single, {
        'name': 'Téléphone',
        'amount': '30000',
        'options': [
          {'kind': 'CASH'},
        ],
      });
      expect(find.text('Sans cet achat'), findsOneWidget);
      expect(find.textContaining('par jour jusqu'), findsOneWidget);
      expect(find.text('Maintenant'), findsOneWidget);
      expect(find.text('Confortable'), findsNWidgets(2));
      expect(find.textContaining('Pour être prêt le'), findsOneWidget); // achat différé : à préparer
      expect(find.text('Pistes à envisager'), findsNothing); // confortable : rien à proposer

      await _tapText(tester, 'Hypothèses du calcul');
      expect(find.textContaining('Solde calculé à partir de vos opérations'), findsOneWidget);
      expect(find.textContaining("jusqu'à votre prochain revenu"), findsOneWidget);
      expect(find.text('Ce sont des estimations : la décision vous appartient.'), findsOneWidget);
    });

    testWidgets('plusieurs façons de payer, achat essentiel', (tester) async {
      final simulator = FakeSimulatorApi(
        purchaseJson: fakeSimulationJson(options: [_installmentsOption()], essential: true),
      );
      final goals = FakeGoalsApi(goals: [fakeGoal(id: 'g-1', name: 'Moto', saved: '25000.00')]);
      await _pump(tester, simulator: simulator, goals: goals);
      await _fillPurchase(tester);
      await _tapText(tester, 'Essentiel');

      await _tapText(tester, 'Ajouter une façon de payer'); // en plusieurs fois par défaut
      await tester.enterText(find.byKey(FieldKeys.simCount(1)), '4');
      await tester.enterText(find.byKey(FieldKeys.simRate(1)), '12,5');
      await _tapText(tester, 'Ajouter une façon de payer');
      await tester.tap(find.text('Avec un objectif').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(FieldKeys.simGoal(2)));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Moto').last);
      await tester.pumpAndSettle();
      expect(find.text('Ajouter une façon de payer'), findsNothing); // trois au plus
      await _tapText(tester, 'Simuler');

      final body = simulator.purchaseRequests.single;
      expect(body['essential'], isTrue);
      expect(body['options'], [
        {'kind': 'CASH'},
        {'kind': 'INSTALLMENTS', 'count': 4, 'frequency': 'MONTHLY', 'interest_rate_pct': '12.5'},
        {'kind': 'GOAL', 'goal_id': 'g-1'},
      ]);
      // Résultat : appréciation serrée, objectif qui ne tient plus, coût du crédit.
      expect(find.text('Essentiel'), findsWidgets);
      expect(find.text('Serré'), findsOneWidget);
      expect(find.textContaining("L'objectif « Scolarité » ne tiendrait plus"), findsOneWidget);
      expect(find.textContaining('dont intérêts'), findsOneWidget);
    });

    testWidgets('pistes proposées et formulaires pré-remplis pour passer à l\'action', (tester) async {
      final simulator = FakeSimulatorApi(
        purchaseJson: fakeSimulationJson(
          options: [_installmentsOption()],
          suggestions: [
            {'code': 'DEFER', 'date': toIsoDate(today().add(const Duration(days: 10)))},
            {'code': 'SPREAD', 'count': 4, 'amount': '7500'},
            {'code': 'USE_GOAL', 'goal_id': 'g-1', 'goal_name': 'Moto', 'amount': '40000'},
            {'code': 'CREATE_GOAL', 'date': toIsoDate(today().add(const Duration(days: 90))), 'weekly': '2308', 'monthly': '10000', 'amount': '30000'},
          ],
        ),
      );
      await _pump(tester, simulator: simulator);
      await _fillPurchase(tester);
      await _tapText(tester, 'Simuler');

      expect(find.text('Pistes à envisager'), findsOneWidget);
      expect(find.textContaining('Attendre le'), findsOneWidget);
      expect(find.textContaining('Payer en 4 fois'), findsOneWidget);
      expect(find.textContaining('« Moto »'), findsOneWidget);
      expect(find.textContaining('Créer un objectif :'), findsOneWidget);

      await _tapText(tester, 'Enregistrer la dépense');
      expect(find.text('Nouvelle dépense'), findsOneWidget);
      expect(find.text('30000'), findsOneWidget); // montant pré-rempli
      expect(find.text('Téléphone'), findsOneWidget); // description pré-remplie
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await _tapText(tester, 'Créer un objectif');
      expect(find.text('Nouvel objectif'), findsOneWidget);
      expect(find.text('Téléphone'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await _tapText(tester, 'Enregistrer comme dette');
      expect(find.text('Nouvelle dette'), findsOneWidget);
      expect(find.text('3'), findsOneWidget); // 3 échéances, comme l'option simulée
    });

    testWidgets('une erreur du serveur est expliquée', (tester) async {
      final simulator = FakeSimulatorApi()..error = const ApiException(statusCode: 422);
      await _pump(tester, simulator: simulator);
      await _fillPurchase(tester);
      await _tapText(tester, 'Simuler');
      expect(find.textContaining('Simulation impossible'), findsOneWidget);
    });
  });

  group('scénario d\'économie', () {
    testWidgets('choisir une catégorie et un pourcentage, puis lire l\'estimation', (tester) async {
      final simulator = FakeSimulatorApi();
      await _pump(tester, simulator: simulator);
      await _tapText(tester, "Scénario d'économie");

      await _tapText(tester, 'Estimer');
      expect(find.text('Choisissez une catégorie'), findsOneWidget);
      expect(simulator.savingsRequests, isEmpty);

      await tester.tap(find.byKey(FieldKeys.savingsCategory));
      await tester.pumpAndSettle();
      await _tapText(tester, 'Alimentation');
      await _tapText(tester, 'Estimer');

      expect(simulator.savingsRequests.single, {'category_id': 'c-food', 'reduction_pct': 15});
      expect(find.textContaining('Avec −15 %'), findsOneWidget);
      expect(find.textContaining('« Ordinateur » atteint en 5 mois'), findsOneWidget);
      expect(find.textContaining('Catégorie essentielle'), findsOneWidget); // jamais culpabilisant
      expect(find.textContaining("C'est une estimation"), findsOneWidget);
    });

    testWidgets('sans assez d\'historique, aucun chiffre n\'est donné', (tester) async {
      final simulator = FakeSimulatorApi(savingsJson: fakeSavingsJson(sufficient: false, essential: false));
      await _pump(tester, simulator: simulator);
      await _tapText(tester, "Scénario d'économie");
      await tester.tap(find.byKey(FieldKeys.savingsCategory));
      await tester.pumpAndSettle();
      await _tapText(tester, 'Alimentation');
      await _tapText(tester, 'Estimer');

      expect(find.textContaining("Pas encore assez d'historique (12 jours)"), findsOneWidget);
      expect(find.textContaining('Avec −'), findsNothing);
    });
  });
}
