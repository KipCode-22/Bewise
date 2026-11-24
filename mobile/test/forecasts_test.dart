import 'package:bewise/core/l10n/app_strings.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/features/forecasts/data/forecast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 8000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

Future<void> _pump(WidgetTester tester, {FakeForecastsApi? forecasts, FakeTransactionsApi? transactions}) async {
  _useTallScreen(tester);
  await tester.pumpWidget(
    buildTestApp(
      auth: FakeAuthApi(),
      profile: completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      forecasts: forecasts,
      transactions: transactions,
    ),
  );
  await tester.pumpAndSettle();
}

/// Prévisions est dans « Plus » (plus un onglet de la barre du bas).
Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Plus')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  group('lecture des réponses du serveur', () {
    test('prévisions complètes : fourchettes, courbe, catégories, capacité d\'épargne', () {
      final forecast = Forecast.fromJson(fakeForecastJson(risk: 'POSSIBLE'));
      expect(forecast.sufficientHistory, isTrue);
      expect(forecast.uncertainty, 'MEDIUM');
      expect(forecast.month!.total.low, '98000');
      expect(forecast.balance!.points.length, 30);
      expect(forecast.balance!.risk, BalanceRisk.possible);
      expect(forecast.balance!.hasExpected, isTrue);
      expect(forecast.risingCategories.last.changePct, isNull);
      expect(forecast.savingsCapacity!.coversGoals, isFalse);
      expect(forecast.savingsCapacity!.isNegative, isFalse);
    });

    test('historique insuffisant : aucun chiffre', () {
      final forecast = Forecast.fromJson(fakeForecastJson(sufficient: false));
      expect(forecast.sufficientHistory, isFalse);
      expect(forecast.balance, isNull);
      expect(forecast.week, isNull);
    });

    test('textes des prévisions dans les deux langues', () {
      final fr = AppStrings(const Locale('fr'));
      final en = AppStrings(const Locale('en'));
      expect(fr.uncertaintyLabel('LOW'), 'Incertitude faible');
      expect(en.uncertaintyLabel('HIGH'), 'High uncertainty');
      expect(fr.forecastHypothesis('NO_EXPECTED_INCOME_IN_MAIN_CURVE', ''), contains('aucun revenu attendu'));
      expect(en.forecastHypothesis('WINDOW_DAYS', '90'), 'Worked out over the last 90 days.');
      expect(fr.forecastsTitle, 'Prévisions');
    });
  });

  group('écran Prévisions (Plus)', () {
    testWidgets('sans assez d\'historique, une explication et aucun chiffre', (tester) async {
      await _pump(tester);
      await _openTab(tester, 'Prévisions');
      expect(find.textContaining("Pas encore assez d'historique (12 jours)"), findsOneWidget);
      expect(find.text('Votre solde dans les 30 prochains jours'), findsNothing);
    });

    testWidgets('prévisions complètes, présentées comme des estimations', (tester) async {
      await _pump(tester, forecasts: FakeForecastsApi(json: fakeForecastJson()));
      await _openTab(tester, 'Prévisions');

      expect(find.textContaining('distinctes de vos opérations réelles'), findsOneWidget);
      expect(find.text('Incertitude moyenne'), findsOneWidget);
      expect(find.text('Votre solde dans les 30 prochains jours'), findsOneWidget);
      expect(find.textContaining('Point le plus bas'), findsOneWidget);
      expect(find.text('Votre solde reste positif sur la période.'), findsOneWidget);
      expect(find.text('Si vos entrées attendues arrivent'), findsOneWidget); // légende de la seconde courbe
      expect(find.textContaining("n'est pas compté, faute de montant"), findsOneWidget);
      expect(find.text('Les 7 prochains jours'), findsOneWidget);
      expect(find.text('Ce mois-ci'), findsOneWidget);
      expect(find.textContaining('Déjà sorti'), findsOneWidget);
      expect(find.text('Catégories en hausse'), findsOneWidget);
      expect(find.text('Alimentation'), findsOneWidget);
      expect(find.textContaining('+50'), findsOneWidget);
      expect(find.textContaining('Nouvelle :'), findsOneWidget);
      expect(find.text("Capacité d'épargne probable"), findsOneWidget);
      expect(find.textContaining('vous pourriez repousser une échéance'), findsOneWidget);
      expect(find.text('Hypothèses et limites'), findsOneWidget);
      expect(find.textContaining('Calcul sur les 90 derniers jours'), findsOneWidget);
    });

    testWidgets('le risque de solde négatif est annoncé avec sa date', (tester) async {
      await _pump(tester, forecasts: FakeForecastsApi(json: fakeForecastJson(risk: 'LIKELY', rising: false)));
      await _openTab(tester, 'Prévisions');
      expect(find.textContaining('risque de passer sous zéro'), findsOneWidget);
      expect(find.textContaining('vos habitudes sont stables'), findsOneWidget);
    });
  });

  group('accueil', () {
    testWidgets('la carte « Prévision (estimation) » de l\'accueil mène à Plus > Prévisions', (tester) async {
      await _pump(tester, forecasts: FakeForecastsApi(json: fakeForecastJson()));
      expect(find.text('Prévision (estimation)'), findsOneWidget);
      expect(find.textContaining('Sorties du mois : entre'), findsOneWidget);

      await tester.tap(find.text('Prévision (estimation)'));
      await tester.pumpAndSettle();
      expect(find.text('Votre solde dans les 30 prochains jours'), findsOneWidget);
    });

    testWidgets('sans historique suffisant, pas de carte sur l\'accueil', (tester) async {
      await _pump(tester);
      expect(find.text('Prévision (estimation)'), findsNothing);
    });

    testWidgets('ajouter une dépense recharge les prévisions', (tester) async {
      final forecasts = FakeForecastsApi(json: fakeForecastJson());
      await _pump(tester, forecasts: forecasts);
      final before = forecasts.calls;

      await tester.tap(find.byTooltip('Ajouter'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Une dépense'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '2500');
      await tester.tap(find.byKey(const Key('field-category')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alimentation').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(forecasts.calls, greaterThan(before));
    });
  });
}
