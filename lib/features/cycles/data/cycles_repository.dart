import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/cycle_models.dart';

class CyclesRepository {
  CyclesRepository(this._dio);

  final Dio _dio;

  Future<List<CycleSummary>> list() => _call(() async {
    final res = await _dio.get<List<dynamic>>('/cycles');
    return [
      for (final c in res.data!.cast<Map<String, dynamic>>())
        CycleSummary.fromJson(c),
    ];
  });

  Future<CycleDetail> get(String id) => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>('/cycles/$id');
    return CycleDetail.fromJson(res.data!);
  });

  Future<CycleDetail> create({
    required String name,
    required List<String> routineIds,
    int weeks = 8,
  }) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/cycles',
      data: {'name': name, 'routineIds': routineIds, 'weeks': weeks},
    );
    return CycleDetail.fromJson(res.data!);
  });

  Future<CycleDetail> close(String id, {String? notes}) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/cycles/$id/close',
      data: {'notes': ?notes},
    );
    return CycleDetail.fromJson(res.data!);
  });

  Future<CycleDetail> applySuggestion(String id, String suggestionId) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/cycles/$id/suggestions/${Uri.encodeComponent(suggestionId)}/apply',
        );
        return CycleDetail.fromJson(res.data!);
      });

  Future<void> delete(String id) => _call(() async {
    await _dio.delete<void>('/cycles/$id');
  });

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }
}

final cyclesRepositoryProvider = Provider<CyclesRepository>(
  (ref) => CyclesRepository(ref.watch(dioProvider)),
);

/// Ciclos del cliente (se invalida al crear, cerrar o borrar).
final myCyclesProvider = FutureProvider.autoDispose<List<CycleSummary>>(
  (ref) => ref.watch(cyclesRepositoryProvider).list(),
  retry: (_, _) => null,
);
