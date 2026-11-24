import 'package:flutter/widgets.dart';

/// Clés des champs que les tests doivent toucher. Le texte « Catégorie » n'est que l'étiquette dessinée
/// à l'intérieur du champ : elle n'est pas l'élément interactif, d'où l'avertissement de `tap()`.
abstract final class FieldKeys {
  static const category = Key('field-category');

  // Dettes et créances
  static const debtCounterparty = Key('field-debt-counterparty');
  static const debtPrincipal = Key('field-debt-principal');
  static const debtBorrowedOn = Key('field-debt-borrowed-on');
  static const debtRate = Key('field-debt-rate');
  static const debtDueDate = Key('field-debt-due-date');
  static const debtRepaidBefore = Key('field-debt-repaid-before');
  static const installmentCount = Key('field-installment-count');
  static const firstDueDate = Key('field-first-due-date');
  static const installmentAmount = Key('field-installment-amount');
  static const paymentCapital = Key('field-payment-capital');
  static const paymentInterest = Key('field-payment-interest');
  static const monthlyBudget = Key('field-monthly-budget');

  // Simulateur
  static const simName = Key('field-sim-name');
  static const simAmount = Key('field-sim-amount');
  static const simCategory = Key('field-sim-category');
  static const simPurchaseDate = Key('field-sim-purchase-date');
  static const simDeferredDate = Key('field-sim-deferred-date');
  static const savingsCategory = Key('field-savings-category');
  static const savingsPurchase = Key('field-savings-purchase');

  /// Façon de payer n°[index] : nombre d'échéances, taux, objectif.
  static Key simCount(int index) => Key('field-sim-count-$index');
  static Key simRate(int index) => Key('field-sim-rate-$index');
  static Key simGoal(int index) => Key('field-sim-goal-$index');

  /// Échéance saisie à la main n°[index] : sa date et son montant.
  static Key manualDate(int index) => Key('field-manual-date-$index');
  static Key manualAmount(int index) => Key('field-manual-amount-$index');
}
