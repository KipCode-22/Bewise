import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/models/flow_type.dart';
import 'category.dart';

abstract class CategoriesApi {
  /// Catégories communes + personnelles. Les désactivées ne sont renvoyées que sur demande
  /// (écran de gestion) : les sélecteurs de formulaire ne proposent que les actives.
  Future<List<Category>> list({FlowType? type, bool includeInactive = false});

  Future<Category> create({required String name, required FlowType type});

  /// Modifications partielles : `name`, `is_active`, `sort_order`. Le type ne change jamais.
  Future<Category> update(String id, Map<String, dynamic> changes);
}

class HttpCategoriesApi implements CategoriesApi {
  HttpCategoriesApi(this._dio);

  final Dio _dio;

  @override
  Future<List<Category>> list({FlowType? type, bool includeInactive = false}) => guardApi(() async {
        final response = await _dio.get<List<dynamic>>(
          '/categories',
          queryParameters: {
            if (type != null) 'type': type.api,
            if (includeInactive) 'include_inactive': true,
          },
        );
        return response.data!.map((item) => Category.fromJson(item as Map<String, dynamic>)).toList();
      });

  @override
  Future<Category> create({required String name, required FlowType type}) => guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '/categories',
          data: {'name': name, 'type': type.api},
        );
        return Category.fromJson(response.data!);
      });

  @override
  Future<Category> update(String id, Map<String, dynamic> changes) => guardApi(() async {
        final response = await _dio.patch<Map<String, dynamic>>('/categories/$id', data: changes);
        return Category.fromJson(response.data!);
      });
}

final categoriesApiProvider = Provider<CategoriesApi>((ref) => HttpCategoriesApi(ref.watch(apiClientProvider)));
