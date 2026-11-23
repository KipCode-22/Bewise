import 'package:bewise/core/l10n/app_strings.dart';
import 'package:bewise/core/network/api_exception.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/core/utils/formatters.dart';
import 'package:bewise/features/alerts/data/app_alert.dart';
import 'package:bewise/features/alerts/presentation/alert_texts.dart';
import 'package:bewise/features/dashboard/data/dashboard.dart';
import 'package:bewise/features/debts/data/debt.dart';
import 'package:bewise/features/debts/presentation/debt_form_screen.dart';
import 'package:bewise/features/profile/data/profile.dart';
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
  FakeDebtsApi? debts,
  FakeProfileApi? profile,
  FakeDashboardApi? dashboard,
  FakeAlertsApi? alerts,
}) async {
  _useTallScreen(tester);
  await tester.pumpWidget(
    buildTestApp(
      auth: FakeAuthApi(),
      profile: profile ?? completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
      debts: debts,
      dashboard: dashboard,
      alerts: alerts,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  await tester.pumpAndSettle();
}

Future<void> _openDebts(WidgetTester tester) async {
  await _openTab(tester, 'Plus');
  await tester.tap(find.text('Dettes et créances'));
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

/// Ouvre un sélecteur de date et valide la date proposée.
Future<void> _pickDefaultDate(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.text('Enregistrer'));
  await tester.pumpAndSettle();
}

String _iso(int days) {
  final now = today();
  return toIsoDate(DateTime(now.year, now.month, now.day + days));
}

final _schedule = [
  DebtInstallment(
    seq: 1,
    dueDate: DateTime(2026, 10, 1),
    amount: '55000.00',
    paid: '55000.00',
    remaining: '0',
    state: InstallmentState.paid,
  ),
  DebtInstallment(
    seq: 2,
    dueDate: DateTime(2026, 11, 1),
    amount: '55000.00',
    paid: '20000.00',
    remaining: '35000.00',
    state: InstallmentState.late,
  ),
  DebtInstallment(
    seq: 3,
    dueDate: DateTime(2026, 12, 1),
    amount: '55000.00',
    paid: '0',
    remaining: '55000.00',
    state: InstallmentState.pending,
  ),
];

void main() {
  group('lecture des réponses du serveur', () {
    test('une dette du détail : montants en texte, échéancier, historique et doubles comptages', () {
      final debt = Debt.fromJson({
        'id': 'd1',
        'direction': 'OWED',
        'counterparty': 'Crédit du Sahel',
        'counterparty_type': 'MICROFINANCE',
        'principal': '300000.00',
        'borrowed_on': '2026-09-01',
        'due_date': '2027-02-01',
        'interest_rate_pct': '24.000',
        'repayment_mode': 'INSTALLMENTS',
        'repaid_before_tracking': '0.00',
        'note': null,
        'status': 'OVERDUE',
        'remaining_capital': '200000.00',
        'capital_paid': '100000.00',
        'interest_paid': '12000.00',
        'expected_interest': '30000.00',
        'progress_pct': 33.3,
        'overdue_amount': '35000.00',
        'days_overdue': 22,
        'next_due_date': '2026-11-01',
        'next_due_amount': '35000.00',
        'counted_in_balance': false,
        'created_at': '2026-09-01T10:00:00Z',
        'schedule': [
          {'seq': 1, 'due_date': '2026-10-01', 'amount': '55000.00', 'paid': '55000.00', 'remaining': '0', 'state': 'PAID'},
        ],
        'payments': [
          {'id': 'p1', 'capital': '50000.00', 'interest': '5000.00', 'paid_on': '2026-10-01', 'note': null, 'created_at': 'x'},
        ],
        'similar_charges': [
          {'id': 'ch1', 'name': 'Prêt', 'amount': '55000.00'},
        ],
      });
      expect(debt.status, DebtStatus.overdue);
      expect(debt.remainingCapital, '200000.00');
      expect(debt.counterpartyType, CounterpartyType.microfinance);
      expect(debt.repaymentMode, RepaymentMode.installments);
      expect(debt.hasRate, isTrue);
      expect(debt.countedInBalance, isFalse);
      expect(debt.schedule.single.state, InstallmentState.paid);
      expect(debt.payments.single.hasInterest, isTrue);
      expect(debt.similarCharges.single.name, 'Prêt');
    });

    test('le tableau de bord lit les échéances de dettes et la synthèse ; un ancien serveur reste lisible', () {
      final budget = BudgetEstimate.fromJson({
        'status': 'OK',
        'available': '50000',
        'per_day': '5000',
        'days_left': 10,
        'next_income_date': '2026-12-01',
        'assumptions': {
          'balance': '100000',
          'charges_due': '0',
          'charges_until': '2026-12-01',
          'reserved': '0',
          'debts_due': '20000.00',
          'charges_included': true,
          'reserved_included': true,
          'debts_included': true,
        },
      });
      expect(budget.debtsDue, '20000.00');
      expect(budget.debtsIncluded, isTrue);

      final summary = DebtsSummary.fromJson({
        'owed': {
          'count': 1,
          'remaining': '60000.00',
          'overdue_count': 1,
          'overdue_amount': '20000.00',
          'next_due_date': '2026-11-20',
          'next_due_amount': '20000.00',
          'interest_month': '0',
        },
        'lent': {
          'count': 0,
          'remaining': '0',
          'overdue_count': 0,
          'overdue_amount': '0',
          'next_due_date': null,
          'next_due_amount': null,
          'interest_month': '0',
        },
      });
      expect(summary.owed.remaining, '60000.00');
      expect(summary.isEmpty, isFalse);

      // Sans le champ (serveur d'avant l'étape 6) : la question des emprunts n'est pas posée.
      final profile = Profile.fromJson({
        'situation': 'STUDENT',
        'currency': 'XAF',
        'language': 'fr',
        'onboarding_completed': true,
      });
      expect(profile.debtsQuestionAnswered, isTrue);
    });

    test('le taux saisi reste du texte, virgule acceptée, 0 à 300 %', () {
      expect(normalizeRate('12,5'), '12.5');
      expect(normalizeRate('0'), '0');
      expect(normalizeRate('300'), '300');
      expect(normalizeRate('301'), isNull);
      expect(normalizeRate('abc'), isNull);
      expect(trimDecimals('12.500'), '12.5');
      expect(trimDecimals('10.000'), '10');
      expect(trimDecimals('24'), '24');
    });
  });

  group('textes des alertes', () {
    test('les quatre alertes de dettes sont rédigées dans les deux langues', () {
      AppAlert alert(String type, {int days = 3}) =>
          AppAlert(key: 'k', type: type, severity: AlertSeverity.high, factors: const [], subjectName: 'Paul', amount: '20000', days: days);
      final fr = AppStrings(const Locale('fr'));
      final en = AppStrings(const Locale('en'));
      const locale = Locale('fr');

      expect(fr.alertTitle('DEBT_OVERDUE'), 'Remboursement en retard');
      expect(en.alertTitle('RECEIVABLE_DUE_SOON'), 'Repayment expected soon');
      expect(alertBody(fr, alert('DEBT_OVERDUE'), 'XAF', locale), contains('il y a 3 jours'));
      expect(alertBody(fr, alert('DEBT_DUE_SOON', days: 0), 'XAF', locale), contains("aujourd'hui"));
      expect(alertBody(fr, alert('RECEIVABLE_OVERDUE', days: 1), 'XAF', locale), contains('il y a 1 jour'));
      expect(alertBody(en, alert('RECEIVABLE_DUE_SOON'), 'XAF', const Locale('en')), contains('in 3 days'));
      // « remaining » change de sens selon l'alerte : reste à épargner, à rembourser ou à recevoir.
      expect(fr.factorLabel('remaining'), 'Reste à épargner');
      expect(fr.factorLabel('remaining', alertType: 'DEBT_OVERDUE'), 'Reste à rembourser');
      expect(fr.factorLabel('remaining', alertType: 'RECEIVABLE_OVERDUE'), 'Reste à recevoir');
      expect(fr.factorLabel('overdue_amount'), 'Montant en retard');
    });

    testWidgets('« Voir » sur une alerte de dette ouvre la dette concernée', (tester) async {
      final alerts = FakeAlertsApi(alerts: [
        AppAlert(
          key: 'debt_overdue:d-1:2026-11-01',
          type: 'DEBT_OVERDUE',
          severity: AlertSeverity.high,
          subjectId: 'd-1',
          subjectName: 'Crédit du Sahel',
          amount: '35000.00',
          days: 22,
          factors: const [AlertFactor(code: 'remaining', value: '200000.00', kind: 'money')],
        ),
      ]);
      await _pump(tester, alerts: alerts, debts: FakeDebtsApi(debts: [fakeDebt(id: 'd-1')]));
      await _openTab(tester, 'Plus');
      await _tapText(tester, 'Alertes');

      expect(find.text('Remboursement en retard'), findsOneWidget);
      await _tapText(tester, 'Pourquoi cette alerte ?');
      expect(find.text('Reste à rembourser'), findsOneWidget);
      await _tapText(tester, 'Voir');
      expect(find.text('Enregistrer un remboursement'), findsOneWidget); // détail de la dette
    });
  });

  group('liste', () {
    testWidgets('deux côtés : à rembourser et à recevoir, soldées en dernier', (tester) async {
      final debts = FakeDebtsApi(debts: [
        fakeDebt(id: 'd-1', counterparty: 'Crédit du Sahel'),
        fakeDebt(id: 'd-2', counterparty: 'Tante Awa', type: CounterpartyType.individual, status: DebtStatus.settled),
        fakeDebt(id: 'l-1', counterparty: 'Paul', direction: DebtDirection.lent),
      ]);
      await _pump(tester, debts: debts);
      await _openDebts(tester);

      expect(find.text('Crédit du Sahel'), findsOneWidget);
      expect(find.text('Soldées'), findsOneWidget);
      expect(find.text('Paul'), findsNothing);
      expect(find.text('Nouvelle dette'), findsOneWidget);

      await _tapText(tester, 'À recevoir');
      expect(find.text('Paul'), findsOneWidget);
      expect(find.text('Crédit du Sahel'), findsNothing);
      expect(find.text('Nouveau prêt'), findsOneWidget); // le bouton suit l'onglet
      expect(find.textContaining("n'est pas compté dans votre budget"), findsOneWidget);
    });

    testWidgets('sans dette, un message explique à quoi servent les deux côtés', (tester) async {
      await _pump(tester);
      await _openDebts(tester);
      expect(find.text('Aucune dette enregistrée'), findsOneWidget);
      await _tapText(tester, 'À recevoir');
      expect(find.text('Aucun prêt enregistré'), findsOneWidget);
    });
  });

  group('création', () {
    testWidgets('une dette en une fois envoie les bons champs et une clé d\'idempotence', (tester) async {
      final debts = FakeDebtsApi();
      await _pump(tester, debts: debts);
      await _openDebts(tester);
      await _tapText(tester, 'Nouvelle dette');

      await tester.enterText(find.byKey(FieldKeys.debtCounterparty), '  Tante Awa  ');
      await tester.enterText(find.byKey(FieldKeys.debtPrincipal), '150 000');
      await _save(tester);
      expect(debts.created, isEmpty); // date limite obligatoire en une fois
      expect(find.text('Choisissez une date limite.'), findsOneWidget);

      await _pickDefaultDate(tester, FieldKeys.debtDueDate);
      await _save(tester);

      expect(debts.created.single, {
        'direction': 'OWED',
        'counterparty': 'Tante Awa',
        'counterparty_type': 'INDIVIDUAL',
        'principal': '150000',
        'borrowed_on': _iso(0),
        'repayment_mode': 'LUMP_SUM',
        'due_date': _iso(30),
      });
      expect(debts.createKeys.single, isNotEmpty);
      expect(find.text('Tante Awa'), findsOneWidget); // de retour sur la liste, rechargée
    });

    testWidgets('un prêt accordé avec taux : la virgule est acceptée', (tester) async {
      final debts = FakeDebtsApi();
      await _pump(tester, debts: debts);
      await _openDebts(tester);
      await _tapText(tester, 'Nouvelle dette');

      await _tapText(tester, "On me doit (j'ai prêté)");
      expect(find.text('À qui avez-vous prêté ?'), findsOneWidget);
      await tester.enterText(find.byKey(FieldKeys.debtCounterparty), 'Paul');
      await tester.enterText(find.byKey(FieldKeys.debtPrincipal), '40000');
      await tester.enterText(find.byKey(FieldKeys.debtRate), '12,5');
      await _tapText(tester, 'Souple');
      await _save(tester);

      final body = debts.created.single;
      expect(body['direction'], 'LENT');
      expect(body['interest_rate_pct'], '12.5');
      expect(body['repayment_mode'], 'FLEXIBLE');
      expect(body.containsKey('due_date'), isFalse); // souple : date limite facultative
    });

    testWidgets('échéances égales générées par le serveur', (tester) async {
      final debts = FakeDebtsApi();
      await _pump(tester, debts: debts);
      await _openDebts(tester);
      await _tapText(tester, 'Nouvelle dette');

      await tester.enterText(find.byKey(FieldKeys.debtCounterparty), 'Crédit du Sahel');
      await tester.enterText(find.byKey(FieldKeys.debtPrincipal), '300000');
      await _tapText(tester, 'Par échéances');
      await tester.enterText(find.byKey(FieldKeys.installmentCount), '6');
      await _tapText(tester, 'Chaque semaine');
      await tester.enterText(find.byKey(FieldKeys.installmentAmount), '55000');
      await _save(tester);

      final body = debts.created.single;
      expect(body['repayment_mode'], 'INSTALLMENTS');
      expect(body['schedule'], {
        'generate': {'count': 6, 'frequency': 'WEEKLY', 'first_due_date': _iso(30), 'installment_amount': '55000'},
      });
    });

    testWidgets('échéances saisies à la main', (tester) async {
      final debts = FakeDebtsApi();
      await _pump(tester, debts: debts);
      await _openDebts(tester);
      await _tapText(tester, 'Nouvelle dette');

      await tester.enterText(find.byKey(FieldKeys.debtCounterparty), 'Banque');
      await tester.enterText(find.byKey(FieldKeys.debtPrincipal), '50000');
      await _tapText(tester, 'Par échéances');
      await _tapText(tester, 'Saisir les échéances');
      await _save(tester);
      expect(find.text('Ajoutez au moins une échéance.'), findsOneWidget);

      await _tapText(tester, 'Ajouter une échéance');
      await _pickDefaultDate(tester, FieldKeys.manualDate(0));
      await tester.enterText(find.byKey(FieldKeys.manualAmount(0)), '25000');
      await _tapText(tester, 'Ajouter une échéance'); // la date suivante est proposée un mois plus tard
      await tester.enterText(find.byKey(FieldKeys.manualAmount(1)), '30000');
      await _save(tester);

      final now = today();
      final first = DateTime(now.year, now.month, now.day + 30);
      expect(debts.created.single['schedule'], {
        'installments': [
          {'due_date': toIsoDate(first), 'amount': '25000'},
          {'due_date': toIsoDate(DateTime(first.year, first.month + 1, first.day)), 'amount': '30000'},
        ],
      });
    });

    testWidgets('un emprunt déjà en partie remboursé envoie le capital déjà remboursé', (tester) async {
      final debts = FakeDebtsApi();
      await _pump(tester, debts: debts);
      await _openDebts(tester);
      await _tapText(tester, 'Nouvelle dette');

      await tester.enterText(find.byKey(FieldKeys.debtCounterparty), 'Banque');
      await tester.enterText(find.byKey(FieldKeys.debtPrincipal), '500000');
      await _tapText(tester, 'Souple');
      await _tapText(tester, "Déjà en partie remboursé avant aujourd'hui");
      await tester.enterText(find.byKey(FieldKeys.debtRepaidBefore), '600000');
      await _save(tester);
      expect(debts.created, isEmpty);
      expect(find.text('Il doit être inférieur au montant de départ.'), findsOneWidget);

      await tester.enterText(find.byKey(FieldKeys.debtRepaidBefore), '200000');
      await _save(tester);
      expect(debts.created.single['repaid_before_tracking'], '200000');
    });
  });

  group('détail et remboursements', () {
    Debt detailed() => fakeDebt(
          id: 'd-1',
          status: DebtStatus.overdue,
          overdue: '35000.00',
          daysOverdue: 22,
          countedInBalance: false,
          schedule: _schedule,
          payments: [
            DebtPayment(id: 'p-1', capital: '50000.00', interest: '5000.00', paidOn: DateTime(2026, 10, 1)),
          ],
          similarCharges: const [SimilarCharge(id: 'ch-1', name: 'Prêt microfinance', amount: '55000.00')],
        );

    testWidgets('le détail montre l\'échéancier, l\'historique et l\'alerte de double comptage', (tester) async {
      await _pump(tester, debts: FakeDebtsApi(debts: [detailed()]));
      await _openDebts(tester);
      await _tapText(tester, 'Crédit du Sahel');

      expect(find.text('Échéancier'), findsOneWidget);
      expect(find.text('Échéance 2'), findsOneWidget);
      expect(find.textContaining('En retard'), findsWidgets);
      expect(find.textContaining('Déjà versé'), findsOneWidget);
      expect(find.text('Historique des remboursements'), findsOneWidget);
      expect(find.textContaining('intérêts'), findsWidgets);
      expect(find.text('Attention au double comptage'), findsOneWidget);
      expect(find.textContaining('Prêt microfinance'), findsOneWidget);
      expect(find.textContaining('Antérieur à votre solde de départ'), findsOneWidget);
      expect(find.textContaining("n'est pas une dépense"), findsOneWidget);
    });

    testWidgets('un remboursement réessayé après une coupure garde la même clé', (tester) async {
      final debts = FakeDebtsApi(debts: [fakeDebt(id: 'd-1')]);
      debts.paymentErrors.add(const ApiException(isNetwork: true));
      await _pump(tester, debts: debts);
      await _openDebts(tester);
      await _tapText(tester, 'Crédit du Sahel');
      await _tapText(tester, 'Enregistrer un remboursement');

      final sheet = find.byType(BottomSheet);
      await tester.enterText(find.byKey(FieldKeys.paymentCapital), '250000');
      await tester.tap(find.descendant(of: sheet, matching: find.text('Enregistrer un remboursement')));
      await tester.pumpAndSettle();
      expect(find.text('Plus que le reste à rembourser.'), findsOneWidget);
      expect(debts.payments, isEmpty);

      await tester.enterText(find.byKey(FieldKeys.paymentCapital), '50000');
      await tester.enterText(find.byKey(FieldKeys.paymentInterest), '5000');
      await tester.tap(find.descendant(of: sheet, matching: find.text('Enregistrer un remboursement')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Connexion impossible'), findsOneWidget); // la feuille reste ouverte

      await tester.tap(find.descendant(of: sheet, matching: find.text('Enregistrer un remboursement')));
      await tester.pumpAndSettle();

      expect(debts.payments.length, 2);
      expect(debts.payments[0].idempotencyKey, debts.payments[1].idempotencyKey);
      expect(debts.payments.last.capital, '50000');
      expect(debts.payments.last.interest, '5000');
      expect(debts.payments.last.paidOn, isNull); // aujourd'hui : le serveur prend sa date
      expect(find.text('Remboursement enregistré'), findsOneWidget);
      expect(find.textContaining('150'), findsWidgets); // reste rechargé depuis le serveur (200 000 - 50 000)
    });

    testWidgets('un remboursement sans montant est refusé avant l\'envoi', (tester) async {
      final debts = FakeDebtsApi(debts: [fakeDebt(id: 'd-1')]);
      await _pump(tester, debts: debts);
      await _openDebts(tester);
      await _tapText(tester, 'Crédit du Sahel');
      await _tapText(tester, 'Enregistrer un remboursement');

      await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Enregistrer un remboursement')));
      await tester.pumpAndSettle();
      expect(find.text('Indiquez un capital ou des intérêts.'), findsOneWidget);
      expect(debts.payments, isEmpty);
    });

    testWidgets('annuler un remboursement demande confirmation', (tester) async {
      final debts = FakeDebtsApi(debts: [detailed()]);
      await _pump(tester, debts: debts);
      await _openDebts(tester);
      await _tapText(tester, 'Crédit du Sahel');

      await tester.tap(find.byTooltip('Annuler ce remboursement'));
      await tester.pumpAndSettle();
      expect(find.text('Annuler ce remboursement ?'), findsOneWidget);
      await _tapText(tester, 'Annuler le remboursement');

      expect(debts.cancelledPayments, ['p-1']);
      expect(find.text('Remboursement annulé'), findsOneWidget);
    });

    testWidgets('modifier une dette n\'envoie que les champs changés', (tester) async {
      final debts = FakeDebtsApi(debts: [detailed()]);
      await _pump(tester, debts: debts);
      await _openDebts(tester);
      await _tapText(tester, 'Crédit du Sahel');
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await _tapText(tester, 'Modifier');

      expect(find.text('Modifier la dette'), findsOneWidget);
      await tester.enterText(find.byKey(FieldKeys.debtCounterparty), 'BICEC');
      await tester.enterText(find.byKey(FieldKeys.debtRate), '');
      await _save(tester);

      expect(debts.updates.single, {'id': 'd-1', 'counterparty': 'BICEC', 'interest_rate_pct': null});
      expect(debts.schedules, isEmpty); // échéancier non touché : pas de PUT
    });

    testWidgets('supprimer une dette demande confirmation', (tester) async {
      final debts = FakeDebtsApi(debts: [fakeDebt(id: 'd-1')]);
      await _pump(tester, debts: debts);
      await _openDebts(tester);
      await _tapText(tester, 'Crédit du Sahel');
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await _tapText(tester, 'Supprimer');
      expect(find.text('Supprimer cette dette ?'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Supprimer')));
      await tester.pumpAndSettle();

      expect(debts.deletedIds, ['d-1']);
      expect(find.text('Aucune dette enregistrée'), findsOneWidget);
    });
  });

  group('stratégies', () {
    testWidgets('comparer avalanche et boule de neige avec un budget mensuel', (tester) async {
      final debts = FakeDebtsApi(
        debts: [fakeDebt(id: 'd-1')],
        strategyResult: const StrategyComparison(
          monthlyBudget: '30000',
          minimumMonthly: '10000',
          cheapest: StrategyKind.avalanche,
          interestSaved: '12000.00',
          avalanche: StrategyResult(
            kind: StrategyKind.avalanche,
            feasible: true,
            months: 7,
            totalInterest: '20000.00',
            order: [
              StrategyStep(debtId: 'a', counterparty: 'Microfinance', remaining: '50000', interestRatePct: '36', paidOffMonth: 2),
              StrategyStep(debtId: 'b', counterparty: 'Ami', remaining: '20000', interestRatePct: '0', paidOffMonth: 7),
            ],
          ),
          snowball: StrategyResult(
            kind: StrategyKind.snowball,
            feasible: true,
            months: 7,
            totalInterest: '32000.00',
            order: [
              StrategyStep(debtId: 'b', counterparty: 'Ami', remaining: '20000', interestRatePct: '0', paidOffMonth: 1),
              StrategyStep(debtId: 'a', counterparty: 'Microfinance', remaining: '50000', interestRatePct: '36', paidOffMonth: 7),
            ],
          ),
        ),
      );
      await _pump(tester, debts: debts);
      await _openDebts(tester);
      await tester.tap(find.byTooltip('Stratégies de remboursement'));
      await tester.pumpAndSettle();

      expect(debts.strategyBudgets, [null]); // d'abord l'ordre seul
      await tester.enterText(find.byKey(FieldKeys.monthlyBudget), '30 000');
      await _tapText(tester, 'Comparer');

      expect(debts.strategyBudgets, [null, '30000']);
      expect(find.text('Avalanche'), findsOneWidget);
      expect(find.text('Boule de neige'), findsOneWidget);
      expect(find.textContaining("Avalanche vous fait économiser"), findsOneWidget);
      expect(find.text('Tout remboursé en 7 mois'), findsNWidgets(2));
      expect(find.text('La moins chère'), findsOneWidget);
      expect(find.textContaining('soldée au mois 1'), findsOneWidget);
      expect(find.textContaining('Minimum demandé'), findsOneWidget);
    });
  });

  group('intégration', () {
    testWidgets('l\'accueil résume dettes et créances, l\'onglet Budget montre les échéances déduites', (tester) async {
      final dashboard = FakeDashboardApi(
        debtsDue: '20000.00',
        debts: DebtsSummary(
          owed: const DebtSideSummary(
            count: 1,
            remaining: '60000.00',
            overdueCount: 1,
            overdueAmount: '20000.00',
            interestMonth: '0',
          ),
          lent: DebtSideSummary(
            count: 1,
            remaining: '15000.00',
            overdueCount: 0,
            overdueAmount: '0',
            interestMonth: '0',
            nextDueDate: DateTime(2026, 12, 1),
          ),
        ),
      );
      await _pump(tester, dashboard: dashboard);

      expect(find.textContaining('À rembourser :'), findsOneWidget);
      expect(find.textContaining('À recevoir :'), findsOneWidget);
      expect(find.textContaining('en retard'), findsWidgets);
      expect(find.textContaining('Échéances de dettes déduites'), findsOneWidget);

      await _openTab(tester, 'Budget');
      expect(find.text('Échéances de dettes'), findsOneWidget);
      expect(find.text('Gérer mes dettes'), findsOneWidget);
      expect(find.textContaining("L'argent prêté n'est compté qu'une fois rendu"), findsOneWidget);
    });

    testWidgets('sans dette ni créance, l\'accueil n\'affiche pas la carte', (tester) async {
      await _pump(tester);
      expect(find.textContaining('À rembourser :'), findsNothing);
    });
  });

  group('question « emprunts en cours ? »', () {
    FakeProfileApi unanswered() => completedProfileApi()
      ..profile = Profile(
        situation: 'STUDENT',
        currency: 'XAF',
        language: 'fr',
        onboardingCompleted: true,
        openingBalance: '150000.00',
        openingBalanceDate: DateTime(2026, 11, 1),
        debtsQuestionAnswered: false,
      );

    testWidgets('« Non » enregistre la réponse et ouvre l\'accueil', (tester) async {
      final profile = unanswered();
      await _pump(tester, profile: profile);

      expect(find.text('Avez-vous des emprunts en cours ?'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await _tapText(tester, "Non, je n'ai pas d'emprunt");

      expect(profile.lastUpdate, {'debts_question_answered': true});
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Avez-vous des emprunts en cours ?'), findsNothing);
    });

    testWidgets('« Oui » ouvre le formulaire ; enregistrer la dette répond à la question', (tester) async {
      final profile = unanswered();
      final debts = FakeDebtsApi();
      await _pump(tester, profile: profile, debts: debts);

      await _tapText(tester, 'Oui, ajouter un emprunt');
      expect(find.text('Nouvelle dette'), findsOneWidget);
      await tester.enterText(find.byKey(FieldKeys.debtCounterparty), 'Banque');
      await tester.enterText(find.byKey(FieldKeys.debtPrincipal), '500000');
      await _tapText(tester, 'Souple');
      await _save(tester);

      expect(debts.created.single['counterparty'], 'Banque');
      expect(profile.lastUpdate, {'debts_question_answered': true});
      expect(find.byType(NavigationBar), findsOneWidget); // accueil
    });

    testWidgets('revenir du formulaire sans enregistrer repose la question', (tester) async {
      await _pump(tester, profile: unanswered());
      await _tapText(tester, 'Oui, ajouter un emprunt');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Avez-vous des emprunts en cours ?'), findsOneWidget);
    });
  });
}
