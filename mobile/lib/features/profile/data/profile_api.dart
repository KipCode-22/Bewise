import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import 'profile.dart';

abstract class ProfileApi {
  Future<Profile> fetch();
  Future<Profile> update(Map<String, dynamic> changes);
}

class HttpProfileApi implements ProfileApi {
  HttpProfileApi(this._dio);

  final Dio _dio;

  @override
  Future<Profile> fetch() => guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>('/profile/me');
        return Profile.fromJson(response.data!);
      });

  @override
  Future<Profile> update(Map<String, dynamic> changes) => guardApi(() async {
        final response = await _dio.patch<Map<String, dynamic>>('/profile/me', data: changes);
        return Profile.fromJson(response.data!);
      });
}

final profileApiProvider = Provider<ProfileApi>((ref) => HttpProfileApi(ref.watch(apiClientProvider)));
