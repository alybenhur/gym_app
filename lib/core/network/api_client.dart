import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/auth_controller.dart';
import '../config/app_config.dart';
import '../storage/token_storage.dart';

const _skipAuth = 'skipAuth';
const _retried = 'retried';

/// Opciones para rutas que no llevan token (login, registro, refresh).
final publicRequest = Options(extra: {_skipAuth: true});

final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.apiUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      contentType: Headers.jsonContentType,
    ),
  );
  dio.interceptors.add(
    AuthInterceptor(
      dio: dio,
      storage: ref.watch(tokenStorageProvider),
      onSessionExpired: () =>
          ref.read(authControllerProvider.notifier).onSessionExpired(),
    ),
  );
  return dio;
});

/// Agrega el token de acceso y, si vence (401), lo renueva una vez y reintenta.
/// Es "queued": las peticiones que fallan a la vez esperan a una sola renovación.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required this.dio,
    required this.storage,
    required this.onSessionExpired,
    Dio? refreshDio,
  }) : _refreshDio =
           refreshDio ??
           Dio(
             BaseOptions(
               baseUrl: dio.options.baseUrl,
               connectTimeout: dio.options.connectTimeout,
               receiveTimeout: dio.options.receiveTimeout,
               contentType: Headers.jsonContentType,
             ),
           );

  final Dio dio;
  final TokenStorage storage;
  final void Function() onSessionExpired;

  /// Cliente aparte (sin este interceptor) para pedir tokens nuevos.
  final Dio _refreshDio;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[_skipAuth] != true) {
      final token = await storage.accessToken;
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final request = err.requestOptions;
    final canRefresh =
        err.response?.statusCode == 401 &&
        request.extra[_skipAuth] != true &&
        request.extra[_retried] != true;
    if (!canRefresh) {
      handler.next(err);
      return;
    }

    try {
      final usedToken = (request.headers['Authorization'] as String?)
          ?.substring(7);
      var current = await storage.accessToken;
      // Si otra petición ya renovó el token, basta con reintentar con el nuevo.
      if (current != null && current == usedToken) current = await _refresh();
      if (current == null) {
        await storage.clear();
        onSessionExpired();
        handler.next(err);
        return;
      }
      final retry = request.copyWith(
        headers: {...request.headers, 'Authorization': 'Bearer $current'},
        extra: {...request.extra, _retried: true},
      );
      handler.resolve(await dio.fetch<dynamic>(retry));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  /// Devuelve el nuevo token de acceso, o null si la sesión ya no es válida.
  /// Un error de red se propaga para no cerrar la sesión por estar sin internet.
  Future<String?> _refresh() async {
    final refreshToken = await storage.refreshToken;
    if (refreshToken == null) return null;
    try {
      final res = await _refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      final data = res.data!;
      final access = data['accessToken'] as String;
      await storage.save(
        access: access,
        refresh: data['refreshToken'] as String,
      );
      return access;
    } on DioException catch (e) {
      if (e.response != null) return null;
      rethrow;
    }
  }
}
