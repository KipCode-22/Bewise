import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/analysis.dart';
import '../data/analysis_api.dart';

/// Analyse des habitudes de l'utilisateur connecté. Rechargée après chaque opération (`refreshMoneyData`).
final analysisProvider = FutureProvider<Analysis?>((ref) async {
  final userId = ref.watch(authControllerProvider.select((session) => session.value?.id));
  if (userId == null) return null;
  return ref.read(analysisApiProvider).fetch();
});
