import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_strings.dart';
import 'app_tab.dart';

/// Cadre de l'application une fois connecté : le contenu de l'onglet actif et la barre du bas.
///
/// Grâce à `StatefulShellRoute`, chaque onglet garde sa propre pile d'écrans et son état
/// (défilement, texte saisi, filtres) quand on passe à un autre onglet.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        // Toucher l'onglet déjà ouvert revient à sa racine (comportement habituel des applications mobiles).
        onDestinationSelected: (index) =>
            navigationShell.goBranch(index, initialLocation: index == navigationShell.currentIndex),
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
