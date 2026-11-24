import 'package:bewise/core/l10n/app_strings.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/features/income/data/income_insights.dart';
import 'package:bewise/features/profile/data/profile.dart';
import 'package:bewise/features/profile/presentation/income_questions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 8000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

Future<void> _openIncome(WidgetTester tester, {FakeIncomeApi? income, FakeProfileApi? profile, FakeGoalsApi? goals}) async {
  _tall(tester);
  await tester.pumpWidget(buildTestApp(
    auth: FakeAuthApi(),
    profile: profile ?? completedProfileApi(),
    storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
    income: income,
    goals: goals,
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Plus')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Mes revenus'));
  await tester.pumpAndSettle();
}

void main() {
  group('questions de revenus', () {
    test('sources et rythme proposés selon la situation', () {
      expect(incomeSourcesFor('STUDENT'), contains('SCHOLARSHIP'));
      expect(incomeSourcesFor('EMPLOYEE'), isNot(contains('SCHOLARSHIP')));
      expect(defaultFrequencyFor('FREELANCE'), 'IRREGULAR');
      expect(defaultFrequencyFor('UNEMPLOYED'), 'NONE');
      expect(defaultFrequencyFor(null), isNull);
    });

    test('les réponses envoyées au serveur : montant en texte, jour de paie seulement si mensuel', () {
      final answers = IncomeAnswers(frequency: 'MONTHLY', amount: '150 000', payday: 28, sources: ['SALARY']);
      expect(answers.toChanges(), {
        'income_frequency': 'MONTHLY',
        'usual_income': '150000',
        'payday': 28,
        'income_sources': ['SALARY'],
      });
      answers.frequency = 'IRREGULAR';
      expect(answers.toChanges()['payday'], isNull);
      answers.amount.text = '';
      expect(answers.toChanges()['usual_income'], isNull); // vide : efface la valeur
      answers.amount.text = 'abc';
      expect(answers.amountIsValid, isFalse);
    });

    testWidgets('modifier ses réponses depuis le profil', (tester) async {
      _tall(tester);
      final profile = completedProfileApi();
      await tester.pumpWidget(buildTestApp(
        auth: FakeAuthApi(),
        profile: profile,
        storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Plus')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profil et paramètres'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mes revenus'));
      await tester.pumpAndSettle();
      expect(find.text('Quelles sont vos ressources ?'), findsOneWidget); // étudiant(e)
      await tester.tap(find.text('Aide familiale'));
      await tester.pump();
      await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Enregistrer')));
      await tester.pumpAndSettle();

      expect(profile.lastUpdate?['income_frequency'], 'MONTHLY');
      expect(profile.lastUpdate?['income_sources'], ['FAMILY_SUPPORT']);
      expect(find.text('Réponses enregistrées'), findsOneWidget);
      expect(find.text('Chaque mois'), findsOneWidget); // affiché sur le profil
    });
  });

  group('Mes revenus', () {
    test('lecture de l\'analyse des revenus', () {
      final insights = IncomeInsights.fromJson(fakeIncomeJson());
      expect(insights.reference, '90000');
      expect(insights.essentials.last.covered, isFalse);
      expect(insights.goalPlan!.proposals.single.proposedMonthly, '10000');
      expect(insights.reserve!.hasSuggestion, isFalse);
      expect(IncomeInsights.fromJson(fakeIncomeJson(sufficient: false)).reference, isNull);
    });

    test('textes dans les deux langues', () {
      final fr = AppStrings(const Locale('fr'));
      final en = AppStrings(const Locale('en'));
      expect(fr.regularityLabel('VERY_VARIABLE'), 'Revenus très variables');
      expect(en.incomeStepTitle('STUDENT'), 'What are your resources?');
      expect(fr.goalPlanConsent, contains('sans votre accord'));
    });

    testWidgets('revenu prudent, essentiel par priorité, réserve et propositions', (tester) async {
      await _openIncome(tester);
      expect(find.text('Vos réponses'), findsOneWidget);
      expect(find.textContaining('Variable, irrégulier'), findsOneWidget);
      expect(find.text('Revenu de référence prudent'), findsOneWidget);
      expect(find.text('Revenus très variables'), findsOneWidget);
      expect(find.textContaining('le 2e plus bas'), findsOneWidget);
      expect(find.text('Vos dépenses essentielles, par priorité'), findsOneWidget);
      expect(find.textContaining('non couverte par le revenu prudent'), findsOneWidget);
      expect(find.text('Réserve de sécurité'), findsOneWidget);
      expect(find.textContaining('6 mois de dépenses essentielles'), findsWidgets);
      expect(find.text('Créer ma réserve de sécurité'), findsOneWidget);
      expect(find.text('Vos objectifs et vos revenus'), findsOneWidget);
      expect(find.textContaining('« Scolarité » : repousser'), findsOneWidget);
      expect(find.textContaining('sans votre accord'), findsWidgets);
    });

    testWidgets('accepter une proposition modifie l\'échéance, et seulement à ce moment-là', (tester) async {
      final goals = FakeGoalsApi(goals: [fakeGoal(id: 'g-1', name: 'Scolarité')]);
      await _openIncome(tester, goals: goals);
      expect(goals.updates, isEmpty); // rien n'est changé sans accord

      await tester.tap(find.text('Accepter'));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      final proposed = DateTime(now.year, now.month, now.day).add(const Duration(days: 180));
      expect(goals.updates.single['id'], 'g-1');
      expect(goals.updates.single['deadline'], '${proposed.year.toString().padLeft(4, '0')}-'
          '${proposed.month.toString().padLeft(2, '0')}-${proposed.day.toString().padLeft(2, '0')}');
      expect(find.text('Échéance mise à jour'), findsOneWidget);
    });

    testWidgets('« Créer ma réserve de sécurité » ouvre un objectif pré-rempli', (tester) async {
      await _openIncome(tester);
      await tester.tap(find.text('Créer ma réserve de sécurité'));
      await tester.pumpAndSettle();
      expect(find.text('Nouvel objectif'), findsOneWidget);
      expect(find.text('Réserve de sécurité'), findsOneWidget);
      expect(find.text('570000'), findsOneWidget);
    });

    testWidgets('une période de faibles revenus est signalée sans dramatiser', (tester) async {
      await _openIncome(tester, income: FakeIncomeApi(json: fakeIncomeJson(low: true)));
      expect(find.text('Période de faibles revenus'), findsOneWidget);
      expect(find.textContaining('Priorité aux dépenses essentielles'), findsOneWidget);
    });

    testWidgets('sans historique, beWise demande le revenu habituel', (tester) async {
      final profile = completedProfileApi()
        ..profile = const Profile(situation: 'STUDENT', currency: 'XAF', language: 'fr', onboardingCompleted: true);
      await _openIncome(tester, income: FakeIncomeApi(json: fakeIncomeJson(sufficient: false)), profile: profile);
      expect(find.textContaining('Indiquez votre revenu habituel'), findsOneWidget);
      expect(find.text('Revenu de référence prudent'), findsNothing);
    });
  });
}
