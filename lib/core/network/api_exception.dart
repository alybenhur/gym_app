import 'package:dio/dio.dart';

/// Error de la API con la forma { code, message } que devuelve el backend.
class ApiException implements Exception {
  const ApiException(this.code, this.message, {this.statusCode});

  final String code;
  final String message;
  final int? statusCode;

  static const _generic = 'Ocurrió un error inesperado. Intenta de nuevo.';
  static const _network =
      'No pudimos conectar con el servidor. Revisa tu conexión e intenta de nuevo.';

  bool get isNetwork => code == 'NETWORK';

  factory ApiException.from(Object error) {
    if (error is ApiException) return error;
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['code'] is String) {
        return ApiException(
          data['code'] as String,
          data['message'] is String ? data['message'] as String : _generic,
          statusCode: error.response?.statusCode,
        );
      }
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.connectionError:
          return const ApiException('NETWORK', _network);
        default:
          return ApiException(
            'UNKNOWN',
            _generic,
            statusCode: error.response?.statusCode,
          );
      }
    }
    return const ApiException('UNKNOWN', _generic);
  }

  @override
  String toString() => 'ApiException($code, $message)';
}
