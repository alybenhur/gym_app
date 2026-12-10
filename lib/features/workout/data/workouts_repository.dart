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

  Future<List<WorkoutLog>> history({String? routineId, int limit = 20}) =>
      _call(() async {
        final res = await _dio.get<List<dynamic>>(
          '/workouts',
          queryParameters: {'limit': limit, 'routineId': ?routineId},
        );
        return [
          for (final w in res.data!.cast<Map<String, dynamic>>())
            WorkoutLog.fromJson(w),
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

final workoutsRepositoryProvider = Provider<WorkoutsRepository>(
  (ref) => WorkoutsRepository(ref.watch(dioProvider)),
);
