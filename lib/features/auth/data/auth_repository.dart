import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/token_storage.dart';
import '../domain/app_user.dart';

class RegisterData {
  const RegisterData({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.password,
  });

  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String password;

  Map<String, dynamic> toJson() => {
    'firstName': firstName,
    'lastName': lastName,
    'email': email,
    'phone': phone,
    'password': password,
    'acceptTerms': true,
  };
}

class AuthRepository {
  AuthRepository(this._dio, this._storage);

  final Dio _dio;
  final TokenStorage _storage;

  Future<AppUser> login({required String email, required String password}) =>
      _authenticate('/auth/login', {'email': email, 'password': password});

  Future<AppUser> register(RegisterData data) =>
      _authenticate('/auth/register', data.toJson());

  /// Recupera la sesión guardada al abrir la app.
  /// Devuelve null si no hay sesión o ya no es válida; sin red lanza el error.
  Future<AppUser?> restoreSession() async {
    final refreshToken = await _storage.refreshToken;
    if (refreshToken == null) return null;
    try {
      return await _authenticate('/auth/refresh', {
        'refreshToken': refreshToken,
      });
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403 || e.statusCode == 400) {
        await _storage.clear();
        return null;
      }
      rethrow;
    }
  }

  /// Datos actuales del usuario (por ejemplo, tras pagar en recepción).
  Future<AppUser> me() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/users/me');
      return AppUser.fromJson(res.data!);
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }

  Future<void> logout() async {
    final refreshToken = await _storage.refreshToken;
    try {
      if (refreshToken != null) {
        await _dio.post<void>(
          '/auth/logout',
          data: {'refreshToken': refreshToken},
          options: publicRequest,
        );
      }
    } on DioException {
      // Aunque el servidor no responda, la sesión local se cierra igual.
    } finally {
      await _storage.clear();
    }
  }

  Future<AppUser> _authenticate(String path, Map<String, dynamic> body) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        path,
        data: body,
        options: publicRequest,
      );
      final data = res.data!;
      await _storage.save(
        access: data['accessToken'] as String,
        refresh: data['refreshToken'] as String,
      );
      return AppUser.fromJson(data['user'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) =>
      AuthRepository(ref.watch(dioProvider), ref.watch(tokenStorageProvider)),
);
