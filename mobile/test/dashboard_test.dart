import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/core/utils/formatters.dart';
import 'package:bewise/features/dashboard/data/dashboard.dart';
import 'package:bewise/shared/widgets/field_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

Future<void> _pumpHome(
  WidgetTester tester, {
  FakeDashboardApi? dashboard,
  FakeProfileApi? profile,
  FakeTransactionsApi? transactions,
}) async {
  _useTallScreen(tester);
  await tester.pumpWidget(
    buildTestApp(
      auth: FakeAuthApi(),
      profile: profile ?? completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      transactions: transactions,
      dashboard: dashboard,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('lecture de la réponse du serveur', () {
    test('toutes les rubriques sont lues, les montants restent du texte', () {
      final dashboard = Dashboard.fromJson({
        'currency': 'XAF',
        'period': {'month': '2026-11', 'date_from': '2026-11-01', 'date_to': '2026-11-30'},
        'balance': {
          'currency': 'XAF',
          'opening_balance': '150000.00',
          'opening_balance_date': '2026-11-01',
          'income_confirmed': '50000.00',
          'expense': '5000.00',
          'balance': '195000.00',
          'income_expected': '20000.00',
        },
        'month': {
          'income_confirmed': '50000.00',
          'income_expected': '20000.00',
          'expense': '5000.00',
          'net': '45000.00',
          'count': 4,
        },
        'comparison': {
          'previous': {'month': '2026-10', 'income_confirmed': '0.00', 'expense': '2000.00'},
          'expense_change_pct': 150.0,
          'income_change_pct': null,
        },
        'expense_by_category': [
          {
            'category_id': 'c1',
            'code': 'food',
            'name': 'Alimentation',
            'is_common': true,
            'amount': '4000.00',
            'share_pct': 80.0,
          },
        ],
        'daily': [
          {'date': '2026-11-01', 'income': '50000.00', 'expense': '4000.00'},
        ],
        'budget': {
          'status': 'OK',
          'available': '96000.00',
          'per_day': '9600',
          'days_left': 10,
          'next_income_date': '2026-11-23',
          'assumptions': {
            'balance': '195000.00',
            'charges_due': '0.00',
            'reserved': '0.00',
            'charges_included': false,
            'reserved_included': false,
          },
        },
      });

      expect(dashboard.month, '2026-11');
      expect(dashboard.totals.expense, '5000.00');
      expect(dashboard.totals.hasExpectedIncome, isTrue);
      expect(dashboard.comparison.expenseChangePct, 150.0);
      expect(dashboard.comparison.incomeChangePct, isNull);
      expect(dashboard.categories.single.sharePct, 80.0);
      expect(dashboard.budget.status, BudgetStatus.ok);
      expect(dashboard.budget.perDay, '9600');
      expect(dashboard.budget.chargesIncluded, isFalse);
    });

    test('un budget sans date de revenu est lu comme tel', () {
      final budget = BudgetEstimate.fromJson({
        'status': 'NO_DATE',
        'available': '1000.00',
        'per_day': null,
        'days_left': null,
        'next_income_date': null,
        'assumptions': {'charges_included': false, 'reserved_included': false},
      });
      expect(budget.status, BudgetStatus.noDate);
      expect(budget.perDay, isNull);
    });
  });

  group('affichage des pourcentages et des mois', () {
    test('pourcentages localisés', () {
      expect(formatPct(50, const Locale('fr')), '50\u00A0%');
      expect(formatPct(12.5, const Locale('fr'), signed: true), '+12,5\u00A0%');
      expect(formatPct(-8, const Locale('en'), signed: true), '\u22128%');
    });

    test('clé de mois attendue par l\'API', () {
      expect(monthKey(DateTime(2026, 3, 15)), '2026-03');
      expect(monthKey(DateTime(2026, 11, 1)), '2026-11');
    });
  });

  testWidgets('l\'accueil affiche le budget, le bilan du mois et la répartition par catégorie', (tester) async {
    await _pumpHome(tester);

    expect(find.text('Budget du jour (estimation)'), findsOneWidget);
    expect(find.textContaining('par jour jusqu'), findsOneWidget);
    expect(find.textContaining('Estimation indicative'), findsOneWidget); // hypothèses visibles
    expect(find.text('Bilan du mois'), findsOneWidget);
    expect(find.textContaining('Dépenses : +150'), findsOneWidget); // comparaison avec le mois précédent
    expect(find.text('Où va votre argent'), findsOneWidget);
    expect(find.text('Alimentation'), findsOneWidget);
    expect(find.text('80\u00A0%'), findsOneWidget);
    expect(find.text('Transport'), findsOneWidget);
  });

  testWidgets('naviguer vers le mois précédent recharge les chiffres et masque le budget du jour', (tester) async {
    final api = FakeDashboardApi();
    await _pumpHome(tester, dashboard: api);

    final nextButton = find.widgetWithIcon(IconButton, Icons.chevron_right_rounded);
    expect(tester.widget<IconButton>(nextButton).onPressed, isNull); // pas de mois futur

    await tester.tap(find.byTooltip('Mois précédent'));
    await tester.pumpAndSettle();

    final now = today();
    expect(api.requestedMonths.last, monthKey(DateTime(now.year, now.month - 1)));
    expect(find.text('Budget du jour (estimation)'), findsNothing); // le budget concerne aujourd'hui
    expect(tester.widget<IconButton>(nextButton).onPressed, isNotNull);
  });

  testWidgets('sans date de prochain revenu, l\'utilisateur peut la renseigner', (tester) async {
    final profile = completedProfileApi();
    await _pumpHome(tester, dashboard: FakeDashboardApi(status: BudgetStatus.noDate), profile: profile);

    expect(find.textContaining('Indiquez la date de votre prochain revenu'), findsOneWidget);

    await tester.tap(find.text('Choisir la date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(profile.lastUpdate, isNotNull);
    expect(profile.lastUpdate!.containsKey('next_income_date'), isTrue);
  });

  testWidgets('un budget épuisé est dit clairement', (tester) async {
    await _pumpHome(tester, dashboard: FakeDashboardApi(status: BudgetStatus.exhausted));
    expect(find.text('Il ne reste plus de budget avant votre prochain revenu.'), findsOneWidget);
  });

  testWidgets('ajouter une dépense recharge le tableau de bord', (tester) async {
    final api = FakeDashboardApi();
    await _pumpHome(tester, dashboard: api, transactions: FakeTransactionsApi());
    final before = api.requestedMonths.length;

    await tester.tap(find.byTooltip('Ajouter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Une dépense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '2500');
    await tester.tap(find.byKey(FieldKeys.category));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alimentation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(api.requestedMonths.length, greaterThan(before));
  });
}
