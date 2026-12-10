import 'package:flutter/material.dart';

import '../../auth/domain/app_user.dart';

enum PlanType {
  monthly('MONTHLY', 'Mensualidad'),
  dayPass('DAY_PASS', 'Pase diario'),
  entryPack('ENTRY_PACK', 'Paquete de entradas');

  const PlanType(this.code, this.label);
  final String code;
  final String label;

  static PlanType parse(Object? value) => PlanType.values.firstWhere(
    (t) => t.code == value,
    orElse: () => PlanType.monthly,
  );
}

class Plan {
  const Plan({
    required this.id,
    required this.name,
    required this.type,
    required this.price,
    this.months,
    this.entries,
    this.validityDays,
    this.active = true,
    this.description,
  });

  final String id;
  final String name;
  final PlanType type;
  final int price;
  final int? months;
  final int? entries;
  final int? validityDays;
  final bool active;
  final String? description;

  /// Qué incluye, en una línea.
  String get summary => switch (type) {
    PlanType.monthly =>
      (months ?? 1) == 1
          ? '1 mes calendario'
          : '${months ?? 1} meses calendario',
    PlanType.dayPass => 'Válido el día de la compra',
    PlanType.entryPack =>
      '${entries ?? 0} entradas · vigencia de ${validityDays ?? 0} días',
  };

  factory Plan.fromJson(Map<String, dynamic> json) => Plan(
    id: json['id'] as String,
    name: json['name'] as String,
    type: PlanType.parse(json['type']),
    price: (json['price'] as num).toInt(),
    months: (json['months'] as num?)?.toInt(),
    entries: (json['entries'] as num?)?.toInt(),
    validityDays: (json['validityDays'] as num?)?.toInt(),
    active: json['active'] != false,
    description: json['description'] as String?,
  );
}

enum PaymentMethod {
  cash('CASH', 'Efectivo', Icons.payments_outlined),
  transfer('TRANSFER', 'Transferencia', Icons.account_balance_outlined),
  card('CARD', 'Tarjeta', Icons.credit_card);

  const PaymentMethod(this.code, this.label, this.icon);
  final String code;
  final String label;
  final IconData icon;

  static PaymentMethod parse(Object? value) => PaymentMethod.values.firstWhere(
    (m) => m.code == value,
    orElse: () => PaymentMethod.cash,
  );
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

String? _name(Object? person) => person is Map<String, dynamic>
    ? '${person['firstName'] ?? ''} ${person['lastName'] ?? ''}'.trim()
    : null;

class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.amount,
    required this.method,
    required this.planName,
    required this.planType,
    this.createdAt,
    this.reference,
    this.coverageFrom,
    this.coverageTo,
    this.entries,
    this.clientName,
    this.registeredByName,
  });

  final String id;
  final int amount;
  final PaymentMethod method;
  final String planName;
  final PlanType planType;
  final DateTime? createdAt;
  final String? reference;
  final DateTime? coverageFrom;
  final DateTime? coverageTo;
  final int? entries;
  final String? clientName;
  final String? registeredByName;

  factory PaymentRecord.fromJson(Map<String, dynamic> json) => PaymentRecord(
    id: json['id'] as String,
    amount: (json['amount'] as num).toInt(),
    method: PaymentMethod.parse(json['method']),
    planName: json['planName'] as String? ?? '',
    planType: PlanType.parse(json['planType']),
    createdAt: _date(json['createdAt']),
    reference: json['reference'] as String?,
    coverageFrom: _date(json['coverageFrom']),
    coverageTo: _date(json['coverageTo']),
    entries: (json['entries'] as num?)?.toInt(),
    clientName: _name(json['user']),
    registeredByName: _name(json['registeredBy']),
  );
}

/// Cierre de caja de un día.
class DailyPayments {
  const DailyPayments({
    required this.total,
    required this.byMethod,
    required this.items,
  });

  final int total;
  final Map<PaymentMethod, int> byMethod;
  final List<PaymentRecord> items;

  factory DailyPayments.fromJson(Map<String, dynamic> json) {
    final raw = json['byMethod'] as Map<String, dynamic>? ?? const {};
    return DailyPayments(
      total: (json['total'] as num).toInt(),
      byMethod: {
        for (final m in PaymentMethod.values)
          m: (raw[m.code] as num?)?.toInt() ?? 0,
      },
      items: [
        for (final item in json['items'] as List<dynamic>)
          PaymentRecord.fromJson(item as Map<String, dynamic>),
      ],
    );
  }
}

class PaymentResult {
  const PaymentResult(this.payment, this.client);

  final PaymentRecord payment;

  /// Cliente con el acceso ya actualizado.
  final AppUser client;

  factory PaymentResult.fromJson(Map<String, dynamic> json) => PaymentResult(
    PaymentRecord.fromJson(json['payment'] as Map<String, dynamic>),
    AppUser.fromJson(json['user'] as Map<String, dynamic>),
  );
}
