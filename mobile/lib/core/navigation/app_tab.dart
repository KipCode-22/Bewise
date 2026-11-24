import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';

/// Onglets de la barre du bas.
///
/// Pour en ajouter un (par exemple « Prévisions ») :
///   1. ajouter une valeur ici (icônes), son libellé dans [label] et dans AppStrings ;
///   2. ajouter sa branche dans `app_router.dart`.
/// Le compilateur signale tout oubli : les `switch` sur cette énumération doivent être complets.
enum AppTab {
  home(Icons.home_outlined, Icons.home_rounded),
  transactions(Icons.receipt_long_outlined, Icons.receipt_long_rounded),
  budget(Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded),
  forecasts(Icons.insights_outlined, Icons.insights_rounded),
  more(Icons.more_horiz_rounded, Icons.more_horiz_rounded);

  const AppTab(this.icon, this.selectedIcon);

  final IconData icon;
  final IconData selectedIcon;

  String label(AppStrings t) => switch (this) {
        AppTab.home => t.tabHome,
        AppTab.transactions => t.tabTransactions,
        AppTab.budget => t.tabBudget,
        AppTab.forecasts => t.tabForecasts,
        AppTab.more => t.tabMore,
      };
}
