import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/models/flow_type.dart';
import 'category.dart';

abstract class CategoriesApi {
  Future<List<Category>> list({FlowType? type});
}

class HttpCategoriesApi implements CategoriesApi {
  HttpCategoriesApi(this._dio);

  final Dio _dio;

  @override
  Future<List<Category>> list({FlowType? type}) => guardApi(() async {
        final response = await _dio.get<List<dynamic>>(
          '/categories',
          queryParameters: {if (type != null) 'type': type.api},
        );
        return response.data!.map((item) => Category.fromJson(item as Map<String, dynamic>)).toList();
      });
}

final categoriesApiProvider = Provider<CategoriesApi>((ref) => HttpCategoriesApi(ref.watch(apiClientProvider)));
