import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/domain/app_user.dart';
import '../../check_in/domain/check_in_models.dart';
import '../../payments/domain/payment_models.dart';

/// Filtros rápidos de la lista de clientes.
enum ClientFilter {
  all('Todos'),
  active('Con plan'),
  none('Sin plan'),
  blocked('Bloqueados'),
  staff('Personal');

  const ClientFilter(this.label);
  final String label;

  Map<String, dynamic> get query => switch (this) {
    ClientFilter.all => {'role': 'CLIENT'},
    ClientFilter.active => {'role': 'CLIENT', 'access': 'ACTIVE'},
    ClientFilter.none => {'role': 'CLIENT', 'access': 'NONE'},
    ClientFilter.blocked => {'status': 'BLOCKED'},
    ClientFilter.staff => {'staff': true},
  };
}

class ClientPage {
  const ClientPage(this.items, this.total);
  final List<AppUser> items;
  final int total;
}

class ClientsRepository {
  ClientsRepository(this._dio);

  final Dio _dio;

  Future<ClientPage> list({
    String query = '',
    ClientFilter filter = ClientFilter.all,
  }) => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/users',
      queryParameters: {
        ...filter.query,
        if (query.trim().isNotEmpty) 'q': query.trim(),
        'limit': 50,
      },
    );
    final data = res.data!;
    return ClientPage([
      for (final u in data['items'] as List<dynamic>)
        AppUser.fromJson(u as Map<String, dynamic>),
    ], (data['total'] as num).toInt());
  });

  Future<AppUser> get(String id) => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>('/users/$id');
    return AppUser.fromJson(res.data!);
  });

  Future<List<PaymentRecord>> payments(String id) => _call(() async {
    final res = await _dio.get<List<dynamic>>('/payments/user/$id');
    return [
      for (final p in res.data!)
        PaymentRecord.fromJson(p as Map<String, dynamic>),
    ];
  });

  Future<List<CheckInEntry>> checkIns(String id) => _call(() async {
    final res = await _dio.get<List<dynamic>>('/check-ins/user/$id');
    return [
      for (final c in res.data!)
        CheckInEntry.fromJson(c as Map<String, dynamic>),
    ];
  });

  /// Solo administrador: cambia el rol o bloquea/activa la cuenta.
  Future<AppUser> update(String id, {UserRole? role, bool? blocked}) =>
      _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/users/$id',
          data: {
            if (role != null) 'role': role.code,
            if (blocked != null) 'status': blocked ? 'BLOCKED' : 'ACTIVE',
          },
        );
        return AppUser.fromJson(res.data!);
      });

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }
}

final clientsRepositoryProvider = Provider<ClientsRepository>(
  (ref) => ClientsRepository(ref.watch(dioProvider)),
);
