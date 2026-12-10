import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/exercise_models.dart';

/// Video elegido en el teléfono (ruta) o en la web (bytes).
class PickedVideo {
  const PickedVideo({required this.name, this.path, this.bytes, this.size = 0});
  final String name;
  final String? path;
  final Uint8List? bytes;
  final int size;
}

class ExercisesRepository {
  ExercisesRepository(this._dio, [Dio? uploader])
    : _uploader = uploader ?? Dio();

  final Dio _dio;

  /// Cliente aparte, sin el token de la API: el video va directo a Cloudinary.
  final Dio _uploader;

  Future<List<Muscle>> muscles() => _call(() async {
    final res = await _dio.get<List<dynamic>>('/muscles');
    return [
      for (final m in res.data!) Muscle.fromJson(m as Map<String, dynamic>),
    ];
  });

  Future<ExerciseDetail> create(Map<String, dynamic> fields) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/exercises',
      data: fields,
    );
    return ExerciseDetail.fromJson(res.data!);
  });

  Future<ExerciseDetail> update(String id, Map<String, dynamic> fields) =>
      _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/exercises/$id',
          data: fields,
        );
        return ExerciseDetail.fromJson(res.data!);
      });

  /// Sube el video a Cloudinary con una firma de la API y lo asocia al ejercicio.
  Future<ExerciseDetail> uploadAnimation(
    String exerciseId,
    PickedVideo video, {
    void Function(double progress)? onProgress,
  }) => _call(() async {
    final sig = (await _dio.post<Map<String, dynamic>>(
      '/media/exercise-animation/signature',
    )).data!;
    final file = video.bytes != null
        ? MultipartFile.fromBytes(video.bytes!, filename: video.name)
        : await MultipartFile.fromFile(video.path!, filename: video.name);
    final uploaded = await _uploader.post<Map<String, dynamic>>(
      sig['uploadUrl'] as String,
      data: FormData.fromMap({
        'api_key': sig['apiKey'],
        'timestamp': sig['timestamp'],
        'signature': sig['signature'],
        'folder': sig['folder'],
        'file': file,
      }),
      onSendProgress: (sent, total) {
        if (total > 0) onProgress?.call(sent / total);
      },
    );
    final body = uploaded.data!;
    final res = await _dio.put<Map<String, dynamic>>(
      '/exercises/$exerciseId/animation',
      data: {
        'publicId': body['public_id'],
        if (body['duration'] is num) 'durationSec': body['duration'],
      },
    );
    return ExerciseDetail.fromJson(res.data!);
  });

  Future<ExerciseDetail> clearAnimation(String exerciseId) => _call(() async {
    final res = await _dio.delete<Map<String, dynamic>>(
      '/exercises/$exerciseId/animation',
    );
    return ExerciseDetail.fromJson(res.data!);
  });

  Future<List<GroupCount>> groups() => _call(() async {
    final res = await _dio.get<List<dynamic>>('/exercises/groups');
    return [
      for (final g in res.data!.cast<Map<String, dynamic>>())
        if (MuscleGroup.parse(g['group']) case final group?)
          GroupCount(group, (g['count'] as num).toInt()),
    ];
  });

  Future<List<ExerciseSummary>> list({
    MuscleGroup? group,
    String query = '',
    Equipment? equipment,
    Difficulty? difficulty,
    String? muscle,
    bool includeInactive = false,
  }) => _call(() async {
    final res = await _dio.get<List<dynamic>>(
      '/exercises',
      queryParameters: {
        if (group != null) 'group': group.code,
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (equipment != null) 'equipment': equipment.code,
        if (difficulty != null) 'difficulty': difficulty.code,
        'muscle': ?muscle,
        if (includeInactive) 'includeInactive': true,
      },
    );
    return [
      for (final e in res.data!)
        ExerciseSummary.fromJson(e as Map<String, dynamic>),
    ];
  });

  Future<ExerciseDetail> get(String id) => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>('/exercises/$id');
    return ExerciseDetail.fromJson(res.data!);
  });

  Future<Muscle> muscle(String slug) => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>('/muscles/$slug');
    return Muscle.fromJson(res.data!);
  });

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }
}

final exercisesRepositoryProvider = Provider<ExercisesRepository>(
  (ref) => ExercisesRepository(ref.watch(dioProvider)),
);
