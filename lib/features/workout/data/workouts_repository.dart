import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/workout_models.dart';

class WorkoutsRepository {
  WorkoutsRepository(this._dio);

  final Dio _dio;

  /// Última sesión de la rutina (null si nunca la ha entrenado).
  Future<WorkoutLog?> last(String routineId) => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/workouts/last',
      queryParameters: {'routineId': routineId},
    );
    final w = res.data?['workout'];
    return w is Map<String, dynamic> ? WorkoutLog.fromJson(w) : null;
  });

  Future<WorkoutLog> save(Map<String, dynamic> body) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>('/workouts', data: body);
    return WorkoutLog.fromJson(res.data!);
  });

  /// Historial, del más reciente al más antiguo. [before]: para la página
  /// siguiente, la fecha de fin de la última sesión ya cargada.
  Future<List<WorkoutLog>> history({
    String? routineId,
    int limit = 20,
    DateTime? before,
  }) => _call(() async {
    final res = await _dio.get<List<dynamic>>(
      '/workouts',
      queryParameters: {
        'limit': limit,
        'routineId': ?routineId,
        if (before != null) 'before': before.toUtc().toIso8601String(),
      },
    );
    return [
      for (final w in res.data!.cast<Map<String, dynamic>>())
        WorkoutLog.fromJson(w),
    ];
  });

  Future<WorkoutStats> stats({int weeks = 8}) => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/workouts/stats',
      queryParameters: {'weeks': weeks},
    );
    return WorkoutStats.fromJson(res.data!);
  });

  /// Fuerza estimada (1RM) por ejercicio y semana.
  Future<StrengthReport> strength({int weeks = 12}) => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/workouts/strength',
      queryParameters: {'weeks': weeks},
    );
    return StrengthReport.fromJson(res.data!);
  });

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }
}

final workoutsRepositoryProvider = Provider<WorkoutsRepository>(
  (ref) => WorkoutsRepository(ref.watch(dioProvider)),
);
