import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/forecast.dart';
import '../data/forecasts_api.dart';

/// Prévisions de l'utilisateur connecté. Rechargées après chaque opération sur l'argent (`refreshMoneyData`).
final forecastProvider = FutureProvider<Forecast?>((ref) async {
  final userId = ref.watch(authControllerProvider.select((session) => session.value?.id));
  if (userId == null) return null;
  return ref.read(forecastsApiProvider).fetch();
});
