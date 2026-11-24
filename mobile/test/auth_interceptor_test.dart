import 'dart:convert';
import 'dart:typed_data';

import 'package:bewise/core/network/api_client.dart';
import 'package:bewise/core/network/api_exception.dart';
import 'package:bewise/core/storage/token_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Faux serveur : répond selon la requête et garde la liste des appels reçus.
class ScriptedAdapter implements HttpClientAdapter {
  ScriptedAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  int count(String path) => requests.where((r) => r.path == path).length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object json, int status) => ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

const _me = {'id': '1', 'email': 'alice@example.com', 'role': 'USER'};

void main() {
  test('renouvelle le jeton une fois puis relance la requête', () async {
    final storage = InMemoryTokenStorage(access: 'old', refresh: 'r1');
    var expired = 0;
    final adapter = ScriptedAdapter((options) {
      if (options.path == '/auth/refresh') {
        return jsonBody({'access_token': 'new', 'refresh_token': 'r2', 'token_type': 'bearer', 'expires_in': 900}, 200);
      }
      if (options.headers['Authorization'] == 'Bearer new') return jsonBody(_me, 200);
      return jsonBody({'detail': 'Jeton invalide ou expiré.'}, 401);
    });
    final dio = buildApiClient(
      baseUrl: 'http://test/api/v1',
      storage: storage,
      onSessionExpired: () => expired++,
      adapter: adapter,
    );

    final response = await dio.get<Map<String, dynamic>>('/users/me');

    expect(response.statusCode, 200);
    expect(response.data!['email'], 'alice@example.com');
    expect(await storage.readAccessToken(), 'new');
    expect(await storage.readRefreshToken(), 'r2');
    expect(adapter.count('/auth/refresh'), 1);
    expect(expired, 0);
  });

  test('termine la session quand le refresh token est refusé', () async {
    final storage = InMemoryTokenStorage(access: 'old', refresh: 'r1');
    var expired = 0;
    final adapter = ScriptedAdapter((options) => jsonBody({'detail': 'Session expirée.'}, 401));
    final dio = buildApiClient(
      baseUrl: 'http://test/api/v1',
      storage: storage,
      onSessionExpired: () => expired++,
      adapter: adapter,
    );

    await expectLater(dio.get<Map<String, dynamic>>('/users/me'), throwsA(isA<DioException>()));

    expect(expired, 1);
    expect(await storage.readAccessToken(), isNull);
    expect(await storage.readRefreshToken(), isNull);
  });

  test('plusieurs requêtes expirées en même temps ne renouvellent le jeton qu\'une fois', () async {
    final storage = InMemoryTokenStorage(access: 'old', refresh: 'r1');
    final adapter = ScriptedAdapter((options) {
      if (options.path == '/auth/refresh') {
        return jsonBody({'access_token': 'new', 'refresh_token': 'r2', 'token_type': 'bearer', 'expires_in': 900}, 200);
      }
      if (options.headers['Authorization'] == 'Bearer new') return jsonBody(_me, 200);
      return jsonBody({'detail': 'Jeton invalide ou expiré.'}, 401);
    });
    final dio = buildApiClient(
      baseUrl: 'http://test/api/v1',
      storage: storage,
      onSessionExpired: () {},
      adapter: adapter,
    );

    final responses = await Future.wait([
      dio.get<Map<String, dynamic>>('/users/me'),
      dio.get<Map<String, dynamic>>('/users/me'),
    ]);

    expect(responses.every((r) => r.statusCode == 200), isTrue);
    expect(adapter.count('/auth/refresh'), 1);
  });

  test('n\'ajoute pas de jeton aux routes /auth/', () async {
    final storage = InMemoryTokenStorage(access: 'old', refresh: 'r1');
    final adapter = ScriptedAdapter((options) => jsonBody({'ok': true}, 200));
    final dio = buildApiClient(
      baseUrl: 'http://test/api/v1',
      storage: storage,
      onSessionExpired: () {},
      adapter: adapter,
    );

    await dio.post<Map<String, dynamic>>('/auth/login', data: {'email': 'a', 'password': 'b'});

    expect(adapter.requests.single.headers.containsKey('Authorization'), isFalse);
  });

  test('les routes de connexion partent sans jeton, la double authentification avec', () async {
    final storage = InMemoryTokenStorage(access: 'tok', refresh: 'r1');
    final adapter = ScriptedAdapter((options) => jsonBody({'enabled': false, 'required': false}, 200));
    final dio = buildApiClient(baseUrl: 'http://test/api/v1', storage: storage, onSessionExpired: () {}, adapter: adapter);

    await dio.post<void>('/auth/login', data: {'email': 'a@b.c', 'password': 'x'});
    await dio.get<void>('/auth/2fa');
    expect(adapter.requests[0].headers['Authorization'], isNull);
    expect(adapter.requests[1].headers['Authorization'], 'Bearer tok');
  });

  test('le code et le délai d\'une réponse 429 sont lus', () async {
    final storage = InMemoryTokenStorage();
    final adapter = ScriptedAdapter((options) => ResponseBody.fromString(
          jsonEncode({'detail': 'Trop de tentatives.', 'code': 'TOO_MANY_ATTEMPTS'}),
          429,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
            'retry-after': ['840'],
          },
        ));
    final dio = buildApiClient(baseUrl: 'http://test/api/v1', storage: storage, onSessionExpired: () {}, adapter: adapter);
    try {
      await guardApi(() => dio.post<void>('/auth/login', data: {}));
      fail('429 attendu');
    } on ApiException catch (e) {
      expect(e.statusCode, 429);
      expect(e.code, 'TOO_MANY_ATTEMPTS');
      expect(e.retryAfter, const Duration(seconds: 840));
    }
  });
}
