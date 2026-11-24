import 'package:bewise/core/l10n/app_strings.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/features/alerts/data/app_alert.dart';
import 'package:bewise/features/alerts/presentation/alert_texts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

const _fr = AppStrings(Locale('fr'));
const _en = AppStrings(Locale('en'));

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

Future<void> _pump(WidgetTester tester, {FakeAlertsApi? alerts, FakeAuthApi? auth}) async {
  _useTallScreen(tester);
  await tester.pumpWidget(
    buildTestApp(
      auth: auth ?? FakeAuthApi(),
      profile: completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      alerts: alerts,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  await tester.pumpAndSettle();
}

Future<void> _openAlerts(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Alertes'));
  await tester.pumpAndSettle();
}

void main() {
  group('lecture des réponses du serveur', () {
    test('une alerte porte un type, des valeurs et les facteurs qui l\'expliquent', () {
      final alert = AppAlert.fromJson({
        'key': 'charge_overdue:c1:2026-11-10',
        'type': 'CHARGE_OVERDUE',
        'severity': 'HIGH',
        'subject_id': 'c1',
        'subject_name': 'Loyer',
        'amount': '50000.00',
        'days': 3,
        'date': '2026-11-10',
        'factors': [
          {'code': 'amount', 'value': '50000.00', 'kind': 'money'},
          {'code': 'days_overdue', 'value': 3, 'kind': 'number'},
        ],
        'dismissed': false,
      });
      expect(alert.severity, AlertSeverity.high);
      expect(alert.amount, '50000.00'); // le montant reste du texte
      expect(alert.factor('days_overdue'), '3');
      expect(alert.factor('inexistant'), isNull);
      expect(alert.date, DateTime(2026, 11, 10));
    });

    test('un type ou une gravité inconnus (serveur plus récent) ne font pas planter', () {
      final alert = AppAlert.fromJson({
        'key': 'nouveau:1',
        'type': 'TYPE_DU_FUTUR',
        'severity': 'CRITIQUE',
        'subject_id': null,
        'subject_name': null,
        'amount': null,
        'days': null,
        'date': null,
        'factors': [],
        'dismissed': false,
      });
      expect(alert.severity, AlertSeverity.medium);
      expect(_fr.alertTitle(alert.type), 'Alerte'); // titre générique
      expect(alertBody(_fr, alert, 'XAF', const Locale('fr')), '');
    });
  });

  group('messages composés dans la langue de l\'utilisateur', () {
    const locale = Locale('fr');

    test('charge en retard : singulier et pluriel', () {
      expect(alertBody(_fr, fakeAlert(days: 3), 'XAF', locale), contains('il y a 3 jours'));
      expect(alertBody(_fr, fakeAlert(days: 1), 'XAF', locale), contains('il y a 1 jour.'));
      expect(alertBody(_en, fakeAlert(days: 3), 'XAF', const Locale('en')), contains('3 days ago'));
    });

    test('charge proche : « aujourd\'hui » quand c\'est le jour même', () {
      final today = fakeAlert(type: 'CHARGE_DUE_SOON', severity: AlertSeverity.medium, days: 0);
      final soon = fakeAlert(type: 'CHARGE_DUE_SOON', severity: AlertSeverity.medium, days: 2);
      expect(alertBody(_fr, today, 'XAF', locale), contains("aujourd'hui"));
      expect(alertBody(_fr, soon, 'XAF', locale), contains('dans 2 jours'));
    });

    test('objectif à risque : le pourcentage vient du facteur « progress »', () {
      final alert = fakeAlert(
        type: 'GOAL_AT_RISK',
        severity: AlertSeverity.medium,
        name: 'Ordinateur',
        days: 10,
        factors: const [AlertFactor(code: 'progress', value: '25.0', kind: 'percent')],
      );
      final body = alertBody(_fr, alert, 'XAF', locale);
      expect(body, contains('Ordinateur'));
      expect(body, contains('10 jours'));
      expect(body, contains('25\u00A0%'));
    });

    test('les valeurs des facteurs sont mises en forme selon leur genre', () {
      expect(factorValue(const AlertFactor(code: 'a', value: '50000.00', kind: 'money'), 'XAF', locale), contains('FCFA'));
      expect(factorValue(const AlertFactor(code: 'p', value: '25.0', kind: 'percent'), 'XAF', locale), '25\u00A0%');
      expect(factorValue(const AlertFactor(code: 'n', value: '3', kind: 'number'), 'XAF', locale), '3');
    });
  });

  testWidgets('la cloche de l\'accueil affiche le nombre d\'alertes', (tester) async {
    await _pump(
      tester,
      alerts: FakeAlertsApi(alerts: [fakeAlert(), fakeAlert(key: 'budget_low:none', type: 'BUDGET_LOW')]),
    );
    final badge = tester.widget<Badge>(find.byType(Badge));
    expect(badge.isLabelVisible, isTrue);
    expect(find.descendant(of: find.byType(Badge), matching: find.text('2')), findsOneWidget);
  });

  testWidgets('sans alerte, la pastille est masquée et l\'écran le dit', (tester) async {
    await _pump(tester);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse); // pas de faux chiffre

    await _openAlerts(tester);
    expect(find.text('Aucune alerte'), findsOneWidget);
  });

  testWidgets('l\'écran liste les alertes avec un message clair', (tester) async {
    await _pump(tester, alerts: FakeAlertsApi(alerts: [fakeAlert()]));
    await _openAlerts(tester);

    expect(find.text('Charge en retard'), findsOneWidget);
    expect(find.textContaining('Loyer'), findsOneWidget);
    expect(find.textContaining('il y a 3 jours'), findsOneWidget);
  });

  testWidgets('« Pourquoi cette alerte ? » montre les chiffres qui l\'ont déclenchée', (tester) async {
    await _pump(tester, alerts: FakeAlertsApi(alerts: [fakeAlert()]));
    await _openAlerts(tester);

    await tester.tap(find.text('Pourquoi cette alerte ?'));
    await tester.pumpAndSettle();

    expect(find.text(_fr.factorLabel('amount')), findsOneWidget);
    expect(find.text(_fr.factorLabel('days_overdue')), findsOneWidget);
  });

  testWidgets('ignorer une alerte la masque et retire la pastille', (tester) async {
    final api = FakeAlertsApi(alerts: [fakeAlert()]);
    await _pump(tester, alerts: api);
    await _openAlerts(tester);

    await tester.tap(find.text('Ignorer'));
    await tester.pumpAndSettle();

    expect(api.dismissedKeys, ['charge_overdue:ch-1:2026-11-10']);
    expect(find.text('Aucune alerte'), findsOneWidget);
  });

  testWidgets('« Voir » mène à l\'écran concerné', (tester) async {
    await _pump(tester, alerts: FakeAlertsApi(alerts: [fakeAlert()]));
    await _openAlerts(tester);

    await tester.tap(find.text('Voir'));
    await tester.pumpAndSettle();

    expect(find.descendant(of: find.byType(AppBar), matching: find.text('Charges récurrentes')), findsOneWidget);
  });

  testWidgets('l\'onglet Budget renvoie vers les alertes', (tester) async {
    await _pump(tester);
    await _openTab(tester, 'Budget');

    await tester.tap(find.text('Voir mes alertes'));
    await tester.pumpAndSettle();

    expect(find.descendant(of: find.byType(AppBar), matching: find.text('Alertes')), findsOneWidget);
  });

  group('« Bientôt » seulement sur ce qui n\'existe pas encore', () {
    testWidgets('Charges, Objectifs et Alertes sont disponibles : aucune pastille', (tester) async {
      await _pump(tester);
      await _openTab(tester, 'Plus');

      for (final label in ['Alertes', 'Charges récurrentes', "Objectifs d'épargne"]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // Seul Portefeuilles reste à venir (le Simulateur existe depuis l'étape 7).
      expect(find.text('Bientôt'), findsNWidgets(1));
    });

    testWidgets('un ADMIN voit en plus Administration, encore à venir', (tester) async {
      await _pump(tester, auth: FakeAuthApi(role: 'ADMIN'));
      await _openTab(tester, 'Plus');
      // L'administration existe depuis l'étape 11 : seul Portefeuilles reste « Bientôt ».
      expect(find.text('Bientôt'), findsNWidgets(1));
    });
  });
}
