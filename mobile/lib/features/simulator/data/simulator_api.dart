import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import 'simulation.dart';

/// Le simulateur ne modifie rien côté serveur : chaque appel est un calcul à la demande.
abstract class SimulatorApi {
  /// « Et si j'achète ? » : {name, amount, purchase_date?, deferred_date?, category_id?, essential?, options}.
  Future<PurchaseSimulation> purchase(Map<String, dynamic> body);

  /// « Scénario d'économie » : {category_id, reduction_pct, purchase_amount?}.
  Future<SavingsScenario> savings(Map<String, dynamic> body);
}

class HttpSimulatorApi implements SimulatorApi {
  HttpSimulatorApi(this._dio);

  final Dio _dio;

  /// Date locale du téléphone (as_of), comme le tableau de bord : le « jour » dépend du fuseau.
  Map<String, dynamic> get _asOf => {'as_of': toIsoDate(today())};

  @override
  Future<PurchaseSimulation> purchase(Map<String, dynamic> body) => guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>('/simulator/purchase', data: body, queryParameters: _asOf);
        return PurchaseSimulation.fromJson(response.data!);
      });

  @override
  Future<SavingsScenario> savings(Map<String, dynamic> body) => guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>('/simulator/savings', data: body, queryParameters: _asOf);
        return SavingsScenario.fromJson(response.data!);
      });
}

final simulatorApiProvider = Provider<SimulatorApi>((ref) => HttpSimulatorApi(ref.watch(apiClientProvider)));
