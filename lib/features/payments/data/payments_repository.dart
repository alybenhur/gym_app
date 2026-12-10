import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/payment_models.dart';

class PaymentsRepository {
  PaymentsRepository(this._dio);

  final Dio _dio;

  Future<List<Plan>> plans({bool includeInactive = false}) => _call(() async {
    final res = await _dio.get<List<dynamic>>(
      '/plans',
      queryParameters: {if (includeInactive) 'includeInactive': true},
    );
    return [
      for (final p in res.data!) Plan.fromJson(p as Map<String, dynamic>),
    ];
  });

  Future<Plan> createPlan(Map<String, dynamic> fields) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>('/plans', data: fields);
    return Plan.fromJson(res.data!);
  });

  Future<Plan> updatePlan(String id, Map<String, dynamic> fields) =>
      _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/plans/$id',
          data: fields,
        );
        return Plan.fromJson(res.data!);
      });

  Future<PaymentResult> pay({
    required String userId,
    required String planId,
    required PaymentMethod method,
    String? reference,
  }) => _call(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/payments',
      data: {
        'userId': userId,
        'planId': planId,
        'method': method.code,
        if (reference != null && reference.trim().isNotEmpty)
          'reference': reference.trim(),
      },
    );
    return PaymentResult.fromJson(res.data!);
  });

  Future<DailyPayments> today() => _call(() async {
    final res = await _dio.get<Map<String, dynamic>>('/payments');
    return DailyPayments.fromJson(res.data!);
  });

  Future<List<PaymentRecord>> mine() => _call(() async {
    final res = await _dio.get<List<dynamic>>('/payments/me');
    return [
      for (final p in res.data!)
        PaymentRecord.fromJson(p as Map<String, dynamic>),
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

final paymentsRepositoryProvider = Provider<PaymentsRepository>(
  (ref) => PaymentsRepository(ref.watch(dioProvider)),
);
