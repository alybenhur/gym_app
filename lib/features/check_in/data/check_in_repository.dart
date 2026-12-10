import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/domain/app_user.dart';
import '../domain/check_in_models.dart';

class CheckInRepository {
  CheckInRepository(this._dio);

  final Dio _dio;

  Future<QrToken> qrToken() => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>('/check-ins/qr-token');
    return QrToken.fromJson(res.data!);
  });

  Future<CheckInResult> scan(String token) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/check-ins/scan',
      data: {'token': token},
    );
    return CheckInResult.fromJson(res.data!);
  });

  Future<CheckInResult> manual(String userId) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/check-ins/manual',
      data: {'userId': userId},
    );
    return CheckInResult.fromJson(res.data!);
  });

  Future<List<CheckInEntry>> today() => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>('/check-ins');
    return [
      for (final item in res.data!['items'] as List<dynamic>)
        CheckInEntry.fromJson(item as Map<String, dynamic>),
    ];
  });

  Future<List<AppUser>> searchClients(String query) => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/users',
      queryParameters: {
        if (query.trim().isNotEmpty) 'q': query.trim(),
        'role': 'CLIENT',
        'limit': 20,
      },
    );
    return [
      for (final item in res.data!['items'] as List<dynamic>)
        AppUser.fromJson(item as Map<String, dynamic>),
    ];
  });

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }
}

final checkInRepositoryProvider = Provider<CheckInRepository>(
  (ref) => CheckInRepository(ref.watch(dioProvider)),
);
