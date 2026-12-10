import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/domain/app_user.dart';
import '../domain/physical_profile.dart';

class ProfileRepository {
  ProfileRepository(this._dio);

  final Dio _dio;

  /// Guarda el perfil físico y devuelve el usuario actualizado.
  Future<AppUser> save(PhysicalProfile profile) async {
    try {
      final res = await _dio.patch<Map<String, dynamic>>(
        '/users/me/profile',
        data: profile.toJson(),
      );
      return AppUser.fromJson(res.data!);
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(dioProvider)),
);
