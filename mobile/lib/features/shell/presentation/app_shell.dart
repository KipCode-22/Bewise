import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';

/// Les onglets de la barre du bas, dans l'ordre d'affichage.
///
/// Pour ajouter « Prévisions » plus tard :
///   1. ajouter une valeur ici, à la bonne place (ex. entre `budget` et `more`) ;
///   2. ajouter son texte dans `AppStrings` (`tabForecast`) et le `case` de `label` ;
///   3. ajouter une `StatefulShellBranch` à la même position dans `app_router.dart`.
/// L'ordre des valeurs doit être le même que l'ordre des branches du routeur.
enum AppTab {
  home(Icons.home_outlined, Icons.home_rounded),
  transactions(Icons.receipt_long_outlined, Icons.receipt_long_rounded),
  budget(Icons.pie_chart_outline_rounded, Icons.pie_chart_rounded),
  more(Icons.more_horiz_rounded, Icons.more_horiz_rounded);

  const AppTab(this.icon, this.selectedIcon);

  final IconData icon;
  final IconData selectedIcon;

  String label(AppStrings t) {
    switch (this) {
      case AppTab.home:
        return t.tabHome;
      case AppTab.transactions:
        return t.tabTransactions;
      case AppTab.budget:
        return t.tabBudget;
      case AppTab.more:
        return t.tabMore;
    }
  }
}

/// Coquille de l'application connectée : l'écran de l'onglet actif au-dessus, la barre de navigation en bas.
/// `navigationShell` est fourni par go_router ; c'est lui qui garde l'état de chaque onglet.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) => navigationShell.goBranch(
          index,
          // Toucher l'onglet déjà ouvert ramène à sa première page.
          initialLocation: index == navigationShell.currentIndex,
        ),
        destinations: [
          for (final tab in AppTab.values)
            NavigationDestination(
              icon: Icon(tab.icon),
              selectedIcon: Icon(tab.selectedIcon),
              label: tab.label(t),
            ),
        ],
      ),
    );
  }
}
