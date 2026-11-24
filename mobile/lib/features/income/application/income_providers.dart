import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../profile/application/profile_controller.dart';
import '../data/income_api.dart';
import '../data/income_insights.dart';

/// Revenus irréguliers et plan d'épargne. Se recharge quand le profil change (réponses aux questions de revenus) et
/// après chaque opération (`refreshMoneyData`).
final incomeInsightsProvider = FutureProvider<IncomeInsights?>((ref) async {
  final userId = ref.watch(authControllerProvider.select((session) => session.value?.id));
  if (userId == null) return null;
  ref.watch(profileControllerProvider.select((p) => p.value));
  return ref.read(incomeApiProvider).insights();
});
