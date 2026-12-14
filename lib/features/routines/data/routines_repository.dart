import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/routine_models.dart';

class RoutinesRepository {
  RoutinesRepository(this._dio);

  final Dio _dio;

  Future<List<RoutineSummary>> list() => _call(() async {
    final res = await _dio.get<List<dynamic>>('/routines');
    return [
      for (final r in res.data!.cast<Map<String, dynamic>>())
        RoutineSummary.fromJson(r),
    ];
  });

  Future<RoutineDetail> get(String id) => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>('/routines/$id');
    return RoutineDetail.fromJson(res.data!);
  });

  /// Calcula sin guardar (constructor en vivo).
  Future<RoutinePlan> preview(List<DraftItem> items) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/routines/preview',
      data: {'items': items.map((i) => i.toJson()).toList()},
    );
    return RoutinePlan.fromJson(res.data!);
  });

  Future<RoutineDetail> create({
    required String name,
    required List<int> daysOfWeek,
    String? notes,
    required List<DraftItem> items,
  }) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/routines',
      data: {
        'name': name,
        'daysOfWeek': daysOfWeek,
        'notes': ?notes,
        'items': items.map((i) => i.toJson()).toList(),
      },
    );
    return RoutineDetail.fromJson(res.data!);
  });

  Future<RoutineDetail> update(
    String id, {
    String? name,
    List<int>? daysOfWeek,
    String? notes,
    List<DraftItem>? items,
  }) => _call(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/routines/$id',
      data: {
        'name': ?name,
        'daysOfWeek': ?daysOfWeek,
        'notes': ?notes,
        if (items != null) 'items': items.map((i) => i.toJson()).toList(),
      },
    );
    return RoutineDetail.fromJson(res.data!);
  });

  Future<RoutineDetail> recalculate(String id) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/routines/$id/recalculate',
    );
    return RoutineDetail.fromJson(res.data!);
  });

  Future<void> delete(String id) => _call(() async {
    await _dio.delete<void>('/routines/$id');
  });

  /// Rutinas predefinidas; la recomendada para el cliente va primero.
  Future<List<RoutineTemplate>> templates() => _call(() async {
    final res = await _dio.get<List<dynamic>>('/routine-templates');
    return [
      for (final t in res.data!.cast<Map<String, dynamic>>())
        RoutineTemplate.fromJson(t),
    ];
  });

  /// La plantilla calculada con el perfil del cliente (sin guardar).
  Future<TemplatePreview> templatePreview(String slug) => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/routine-templates/$slug',
    );
    return TemplatePreview.fromJson(res.data!);
  });

  /// Crea una rutina por cada día de la plantilla; devuelve sus ids.
  Future<List<String>> applyTemplate(String slug) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/routine-templates/$slug/apply',
    );
    return (res.data!['ids'] as List).cast<String>();
  });

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }
}

final routinesRepositoryProvider = Provider<RoutinesRepository>(
  (ref) => RoutinesRepository(ref.watch(dioProvider)),
);

/// Lista de rutinas del cliente (se invalida al crear, editar o borrar).
final myRoutinesProvider = FutureProvider.autoDispose<List<RoutineSummary>>(
  (ref) => ref.watch(routinesRepositoryProvider).list(),
  retry: (_, _) => null,
);
