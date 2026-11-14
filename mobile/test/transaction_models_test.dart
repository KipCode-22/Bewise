import 'package:bewise/core/l10n/app_strings.dart';
import 'package:bewise/core/utils/idempotency.dart';
import 'package:bewise/features/transactions/data/transaction.dart';
import 'package:bewise/shared/models/flow_type.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TransactionFilter', () {
    test('un filtre vide n\'est pas actif et n\'envoie aucun paramètre', () {
      const filter = TransactionFilter();
      expect(filter.isActive, isFalse);
      expect(filter.toQuery(), isEmpty);
    });

    test('"ce mois-ci" couvre du 1er au dernier jour du mois', () {
      final filter = const TransactionFilter().withPreset(PeriodPreset.month, now: DateTime(2026, 11, 13));
      expect(filter.toQuery()['date_from'], '2026-11-01');
      expect(filter.toQuery()['date_to'], '2026-11-30');
    });

    test('"7 derniers jours" inclut aujourd\'hui', () {
      final filter = const TransactionFilter().withPreset(PeriodPreset.week, now: DateTime(2026, 11, 13));
      expect(filter.toQuery()['date_from'], '2026-11-07');
      expect(filter.toQuery()['date_to'], '2026-11-13');
    });

    test('changer de type efface la catégorie choisie', () {
      final filter = const TransactionFilter(type: FlowType.expense)
          .withCategory('c-food', 'Alimentation')
          .withType(FlowType.income);
      expect(filter.categoryId, isNull);
      expect(filter.toQuery()['type'], 'INCOME');
    });

    test('le mot-clé est nettoyé avant l\'envoi', () {
      final filter = const TransactionFilter().withQuery('  riz  ');
      expect(filter.toQuery()['q'], 'riz');
      expect(filter.isActive, isTrue);
    });
  });

  group('lecture des réponses du serveur', () {
    test('un montant reste du texte et la catégorie peut manquer', () {
      final tx = Transaction.fromJson({
        'id': 'a',
        'type': 'INCOME',
        'status': 'EXPECTED',
        'amount': '50000.00',
        'occurred_on': '2026-11-20',
        'category': null,
        'description': null,
        'source': 'Bourse',
        'payment_method': null,
      });
      expect(tx.amount, '50000.00');
      expect(tx.category, isNull);
      expect(tx.isExpected, isTrue);
      expect(tx.type, FlowType.income);
    });

    test('les revenus attendus sont détectés dans le solde', () {
      final balance = Balance.fromJson({
        'currency': 'XAF',
        'opening_balance': '150000.00',
        'opening_balance_date': '2026-11-01',
        'income_confirmed': '0.00',
        'expense': '2500.00',
        'balance': '147500.00',
        'income_expected': '20000.00',
      });
      expect(balance.balance, '147500.00');
      expect(balance.hasExpectedIncome, isTrue);
    });
  });

  group('idempotence', () {
    test('une clé fait 32 caractères et deux clés diffèrent', () {
      final first = newIdempotencyKey();
      expect(first.length, 32);
      expect(newIdempotencyKey(), isNot(first));
    });
  });

  group('noms de catégories', () {
    test('traduits selon la langue, avec repli sur le nom du serveur', () {
      const fr = AppStrings(Locale('fr'));
      const en = AppStrings(Locale('en'));
      expect(fr.categoryName('food', 'x'), 'Alimentation');
      expect(en.categoryName('food', 'x'), 'Food');
      expect(fr.categoryName(null, 'Coiffure'), 'Coiffure'); // catégorie personnelle
      expect(fr.categoryName('inconnue', 'Nom serveur'), 'Nom serveur');
    });
  });
}
