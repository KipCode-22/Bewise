import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';

/// État de la double authentification du compte connecté.
class TwoFactorStatus {
  const TwoFactorStatus({required this.enabled, required this.required});

  factory TwoFactorStatus.fromJson(Map<String, dynamic> json) =>
      TwoFactorStatus(enabled: json['enabled'] as bool, required: json['required'] as bool);

  final bool enabled;

  /// Obligatoire pour ce compte (administrateur, si le serveur l'exige).
  final bool required;
}

/// Clé à saisir dans l'application d'authentification. Elle ne protège le compte qu'après confirmation d'un code.
class TwoFactorSetup {
  const TwoFactorSetup({required this.secret, required this.otpauthUri});

  factory TwoFactorSetup.fromJson(Map<String, dynamic> json) =>
      TwoFactorSetup(secret: json['secret'] as String, otpauthUri: json['otpauth_uri'] as String);

  final String secret;
  final String otpauthUri;

  /// La clé par groupes de 4 caractères : plus facile à recopier sans erreur.
  String get groupedSecret =>
      [for (var i = 0; i < secret.length; i += 4) secret.substring(i, (i + 4).clamp(0, secret.length))].join(' ');
}

abstract class TwoFactorApi {
  Future<TwoFactorStatus> status();
  Future<TwoFactorSetup> setup();
  Future<TwoFactorStatus> enable(String code);
  Future<TwoFactorStatus> disable(String code);
}

class HttpTwoFactorApi implements TwoFactorApi {
  HttpTwoFactorApi(this._dio);

  final Dio _dio;

  @override
  Future<TwoFactorStatus> status() => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>('/auth/2fa');
    return TwoFactorStatus.fromJson(response.data!);
  });

  @override
  Future<TwoFactorSetup> setup() => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>('/auth/2fa/setup');
    return TwoFactorSetup.fromJson(response.data!);
  });

  @override
  Future<TwoFactorStatus> enable(String code) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>('/auth/2fa/enable', data: {'code': code});
    return TwoFactorStatus.fromJson(response.data!);
  });

  @override
  Future<TwoFactorStatus> disable(String code) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>('/auth/2fa/disable', data: {'code': code});
    return TwoFactorStatus.fromJson(response.data!);
  });
}

final twoFactorApiProvider = Provider<TwoFactorApi>((ref) => HttpTwoFactorApi(ref.watch(apiClientProvider)));
