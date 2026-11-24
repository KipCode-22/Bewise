import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import 'purchase_tab.dart';
import 'savings_tab.dart';

/// Simulateur de décision financière (cahier §5.2) : « Et si j'achète ? » et « Scénario d'économie ».
/// Rien n'est enregistré ; chaque résultat montre ses hypothèses, et la décision reste à l'utilisateur.
class SimulatorScreen extends StatelessWidget {
  const SimulatorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.simulator, style: theme.textTheme.titleLarge),
          backgroundColor: Colors.transparent,
          scrolledUnderElevation: 0,
          bottom: TabBar(tabs: [Tab(text: t.simTabPurchase), Tab(text: t.simTabSavings)]),
        ),
        // Les deux onglets gardent leur saisie quand on passe de l'un à l'autre.
        body: const SafeArea(child: TabBarView(children: [PurchaseTab(), SavingsTab()])),
      ),
    );
  }
}
