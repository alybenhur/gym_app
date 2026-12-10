import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/core/network/api_client.dart';
import 'package:gym_app/core/storage/token_storage.dart';

/// Servidor falso: /users/me solo acepta el token vigente; /auth/refresh entrega uno nuevo.
class FakeServer implements HttpClientAdapter {
  String validAccess = 'new-access';
  bool refreshAllowed = true;
  int refreshCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/auth/refresh') {
      refreshCalls++;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!refreshAllowed) return _json(401, {'code': 'REFRESH_TOKEN_REUSED'});
      return _json(200, {
        'accessToken': validAccess,
        'refreshToken': 'new-refresh',
      });
    }
    final auth = options.headers['Authorization'];
    if (auth == 'Bearer $validAccess') return _json(200, {'ok': true});
    return _json(401, {'code': 'UNAUTHORIZED'});
  }

  ResponseBody _json(int status, Object body) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  late FakeServer server;
  late TokenStorage storage;
  late Dio dio;
  late int expiredCalls;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    server = FakeServer();
    storage = TokenStorage();
    await storage.save(access: 'old-access', refresh: 'old-refresh');
    expiredCalls = 0;
    dio = Dio(BaseOptions(baseUrl: 'http://api.test'))
      ..httpClientAdapter = server;
    final refreshDio = Dio(BaseOptions(baseUrl: 'http://api.test'))
      ..httpClientAdapter = server;
    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        storage: storage,
        refreshDio: refreshDio,
        onSessionExpired: () => expiredCalls++,
      ),
    );
  });

  test('con token vencido renueva una vez y reintenta la petición', () async {
    final res = await dio.get<Map<String, dynamic>>('/users/me');
    expect(res.statusCode, 200);
    expect(server.refreshCalls, 1);
    expect(await storage.accessToken, 'new-access');
    expect(await storage.refreshToken, 'new-refresh');
  });

  test('varias peticiones a la vez comparten una sola renovación', () async {
    final results = await Future.wait([
      dio.get<dynamic>('/users/me'),
      dio.get<dynamic>('/users/me'),
      dio.get<dynamic>('/users/me'),
    ]);
    expect(results.every((r) => r.statusCode == 200), isTrue);
    // Renovar dos veces con el mismo refresh token cerraría todas las sesiones en el backend.
    expect(server.refreshCalls, 1);
  });

  test('si la renovación falla, cierra la sesión local', () async {
    server.refreshAllowed = false;
    await expectLater(
      dio.get<dynamic>('/users/me'),
      throwsA(isA<DioException>()),
    );
    expect(expiredCalls, 1);
    expect(await storage.refreshToken, isNull);
  });
}
