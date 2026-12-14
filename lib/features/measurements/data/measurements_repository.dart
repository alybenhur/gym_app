import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/measurement_models.dart';

class MeasurementsRepository {
  MeasurementsRepository(this._dio);

  final Dio _dio;

  String _base(String? clientId) =>
      clientId == null ? '/measurements' : '/measurements/clients/$clientId';

  /// Del registro más reciente al más antiguo. [clientId]: medidas de un
  /// cliente (solo recepción y administración).
  Future<List<BodyMeasurement>> list({String? clientId, int limit = 60}) =>
      _call(() async {
        final res = await _dio.get<List<dynamic>>(
          _base(clientId),
          queryParameters: {'limit': limit},
        );
        return [
          for (final m in res.data!.cast<Map<String, dynamic>>())
            BodyMeasurement.fromJson(m),
        ];
      });

  /// Guarda las medidas de [day]; si ese día ya tenía, las reemplaza.
  Future<BodyMeasurement> save({
    required DateTime day,
    required Map<Measure, double> values,
    String? notes,
    String? clientId,
  }) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      _base(clientId),
      data: {
        'day': dayKey(day),
        for (final e in values.entries) e.key.key: e.value,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return BodyMeasurement.fromJson(res.data!);
  });

  Future<void> delete(String id) =>
      _call(() => _dio.delete<void>('/measurements/$id'));

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }
}

final measurementsRepositoryProvider = Provider<MeasurementsRepository>(
  (ref) => MeasurementsRepository(ref.watch(dioProvider)),
);
