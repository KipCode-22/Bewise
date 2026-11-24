import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../categories/data/category.dart';
import 'admin_models.dart';

/// Routes /admin. Le serveur vérifie le rôle à CHAQUE appel : masquer l'écran ne suffirait pas (cahier §2.1).
abstract class AdminApi {
  Future<AdminStats> stats();
  Future<List<AdminUser>> users({String? query, bool? active});
  Future<void> setStatus(String userId, {required bool active});
  Future<SupportInfo> supportAccess(String userId, {required String reason});
  Future<List<AuditEntry>> auditLogs({String? action, int limit = 50, int offset = 0});
  Future<List<AppSettingItem>> settings();
  Future<List<AppSettingItem>> updateSettings(Map<String, Object?> values);
  Future<List<Category>> commonCategories();
  Future<Category> createCommonCategory({required String name, required String type});
  Future<Category> updateCommonCategory(String id, Map<String, dynamic> changes);
}

class HttpAdminApi implements AdminApi {
  HttpAdminApi(this._dio);

  final Dio _dio;

  @override
  Future<AdminStats> stats() => guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>('/admin/stats');
        return AdminStats.fromJson(response.data!);
      });

  @override
  Future<List<AdminUser>> users({String? query, bool? active}) => guardApi(() async {
        final response = await _dio.get<List<dynamic>>(
          '/admin/users',
          queryParameters: {
            if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
            'active': ?active,
            'limit': 100,
          },
        );
        return response.data!.map((item) => AdminUser.fromJson(item as Map<String, dynamic>)).toList();
      });

  @override
  Future<void> setStatus(String userId, {required bool active}) => guardApi(() async {
        await _dio.patch<Map<String, dynamic>>('/admin/users/$userId/status', data: {'is_active': active});
      });

  @override
  Future<SupportInfo> supportAccess(String userId, {required String reason}) => guardApi(() async {
        final response =
            await _dio.post<Map<String, dynamic>>('/admin/users/$userId/support-access', data: {'reason': reason});
        return SupportInfo.fromJson(response.data!);
      });

  @override
  Future<List<AuditEntry>> auditLogs({String? action, int limit = 50, int offset = 0}) => guardApi(() async {
        final response = await _dio.get<List<dynamic>>(
          '/admin/audit-logs',
          queryParameters: {'action': ?action, 'limit': limit, 'offset': offset},
        );
        return response.data!.map((item) => AuditEntry.fromJson(item as Map<String, dynamic>)).toList();
      });

  @override
  Future<List<AppSettingItem>> settings() => guardApi(() async {
        final response = await _dio.get<List<dynamic>>('/admin/settings');
        return response.data!.map((item) => AppSettingItem.fromJson(item as Map<String, dynamic>)).toList();
      });

  @override
  Future<List<AppSettingItem>> updateSettings(Map<String, Object?> values) => guardApi(() async {
        final response = await _dio.patch<List<dynamic>>('/admin/settings', data: {'values': values});
        return response.data!.map((item) => AppSettingItem.fromJson(item as Map<String, dynamic>)).toList();
      });

  @override
  Future<List<Category>> commonCategories() => guardApi(() async {
        final response = await _dio.get<List<dynamic>>('/admin/categories');
        return response.data!.map((item) => Category.fromJson(item as Map<String, dynamic>)).toList();
      });

  @override
  Future<Category> createCommonCategory({required String name, required String type}) => guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>('/admin/categories', data: {'name': name, 'type': type});
        return Category.fromJson(response.data!);
      });

  @override
  Future<Category> updateCommonCategory(String id, Map<String, dynamic> changes) => guardApi(() async {
        final response = await _dio.patch<Map<String, dynamic>>('/admin/categories/$id', data: changes);
        return Category.fromJson(response.data!);
      });
}

final adminApiProvider = Provider<AdminApi>((ref) => HttpAdminApi(ref.watch(apiClientProvider)));
