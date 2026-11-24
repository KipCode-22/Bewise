import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import 'auth_models.dart';

/// Contrat des appels d'authentification (une interface : on peut la remplacer dans les tests).
abstract class AuthApi {
  /// [otp] : code de l'application d'authentification, seulement si le serveur l'a demandé (OTP_REQUIRED).
  Future<TokenPair> login(String email, String password, {String? otp});
  Future<void> register(String email, String password);
  Future<void> forgotPassword(String email);
  Future<void> resetPassword(String email, String code, String newPassword);
  Future<void> logout(String refreshToken);
  Future<SessionUser> me();

  /// Utilisateur connecté : une preuve suffit, [currentPassword] OU [code] reçu par email. Renvoie de nouveaux jetons.
  Future<TokenPair> changePassword({String? currentPassword, String? code, required String newPassword});

  /// Mot de passe actuel oublié : un code à 6 chiffres est envoyé à l'adresse du compte.
  Future<void> requestPasswordCode();
}

class HttpAuthApi implements AuthApi {
  HttpAuthApi(this._dio);

  final Dio _dio;

  @override
  Future<TokenPair> login(String email, String password, {String? otp}) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'email': email, 'password': password, 'otp': ?otp},
    );
    return TokenPair.fromJson(response.data!);
  });

  @override
  Future<void> register(String email, String password) => guardApi(() async {
    await _dio.post<void>('/auth/register', data: {'email': email, 'password': password});
  });

  @override
  Future<void> forgotPassword(String email) => guardApi(() async {
    await _dio.post<void>('/auth/forgot-password', data: {'email': email});
  });

  @override
  Future<void> resetPassword(String email, String code, String newPassword) => guardApi(() async {
    await _dio.post<void>('/auth/reset-password', data: {'email': email, 'code': code, 'new_password': newPassword});
  });

  @override
  Future<void> logout(String refreshToken) => guardApi(() async {
    await _dio.post<void>('/auth/logout', data: {'refresh_token': refreshToken});
  });

  @override
  Future<TokenPair> changePassword({String? currentPassword, String? code, required String newPassword}) =>
      guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '/users/me/password',
          data: {'current_password': ?currentPassword, 'code': ?code, 'new_password': newPassword},
        );
        return TokenPair.fromJson(response.data!);
      });

  @override
  Future<void> requestPasswordCode() => guardApi(() async {
    await _dio.post<void>('/users/me/password/code');
  });

  @override
  Future<SessionUser> me() => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>('/users/me');
    return SessionUser.fromJson(response.data!);
  });
}

final authApiProvider = Provider<AuthApi>((ref) => HttpAuthApi(ref.watch(apiClientProvider)));
