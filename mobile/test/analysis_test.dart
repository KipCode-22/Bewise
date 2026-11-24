import 'package:bewise/core/l10n/app_strings.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/features/analysis/data/analysis.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

Future<void> _openAnalysis(WidgetTester tester, {FakeAnalysisApi? analysis, FakeForecastsApi? forecasts}) async {
  tester.view.physicalSize = const Size(1200, 8000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(buildTestApp(
    auth: FakeAuthApi(),
    profile: completedProfileApi(),
    storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
    analysis: analysis,
    forecasts: forecasts,
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Plus')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Mes habitudes'));
  await tester.pumpAndSettle();
}

void main() {
  test('lecture de l\'analyse : catégories, dépenses qui reviennent, pistes', () {
    final analysis = Analysis.fromJson(fakeAnalysisJson());
    expect(analysis.topCategories.first.essential, isTrue);
    expect(analysis.recurringPatterns.single.category.ref!.id, 'c-transport');
    expect(analysis.unusualExpenses.single.times, 5.0);
    expect(analysis.savingOpportunities.single.estimatedSaving, '1200');
    expect(Analysis.fromJson(fakeAnalysisJson(sufficient: false)).averages, isNull);
  });

  test('textes de l\'analyse dans les deux langues, sans reproche', () {
    final fr = AppStrings(const Locale('fr'));
    final en = AppStrings(const Locale('en'));
    expect(fr.analysisIntro, contains('pas des reproches'));
    expect(fr.opportunitiesNote, contains('jamais concernés'));
    expect(en.patternLine('1,000 FCFA', 'WEEKLY', 6), '1,000 FCFA a week · 6 times');
  });

  testWidgets('l\'écran présente les constats et protège les dépenses essentielles', (tester) async {
    await _openAnalysis(tester);

    expect(find.textContaining('pas des reproches'), findsOneWidget);
    expect(find.textContaining('Sur les 90 derniers jours'), findsOneWidget);
    expect(find.text('En moyenne'), findsOneWidget);
    expect(find.text('Où va votre argent'), findsOneWidget);
    expect(find.text('Évolution sur 3 mois'), findsOneWidget);
    expect(find.textContaining('+26,7'), findsOneWidget);
    expect(find.text('Dépenses qui reviennent'), findsOneWidget);
    expect(find.text('Taxi moto'), findsOneWidget);
    expect(find.text('Petits achats répétés'), findsOneWidget);
    expect(find.textContaining('Environ 10 achats par mois'), findsOneWidget);
    expect(find.text('Dépenses inhabituelles'), findsOneWidget);
    expect(find.text('Fête de famille'), findsOneWidget);
    expect(find.text("Pistes d'économie"), findsOneWidget);
    expect(find.textContaining('Réduire de 10 %'), findsOneWidget);
    expect(find.textContaining('ne sont jamais concernés'), findsOneWidget);
  });

  testWidgets('« Déclarer comme charge » ouvre le formulaire pré-rempli', (tester) async {
    await _openAnalysis(tester);
    await tester.tap(find.text('Déclarer comme charge'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle charge'), findsOneWidget);
    expect(find.text('Taxi moto'), findsOneWidget);
    expect(find.text('1000'), findsOneWidget);
    expect(find.text('Chaque semaine'), findsOneWidget);
  });

  testWidgets('sans assez d\'historique, une explication', (tester) async {
    await _openAnalysis(tester, analysis: FakeAnalysisApi(json: fakeAnalysisJson(sufficient: false)));
    expect(find.textContaining("Pas encore assez d'historique (10 jours)"), findsOneWidget);
    expect(find.text('Où va votre argent'), findsNothing);
  });

  testWidgets('Plus > Prévisions mène à l\'analyse, et le retour ramène aux prévisions', (tester) async {
    tester.view.physicalSize = const Size(1200, 8000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(buildTestApp(
      auth: FakeAuthApi(),
      profile: completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      forecasts: FakeForecastsApi(json: fakeForecastJson()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Plus')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prévisions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Analyser mes habitudes'));
    await tester.pumpAndSettle();
    expect(find.text('Où va votre argent'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Analyser mes habitudes'), findsOneWidget);
  });
}
