import '../../profile/domain/physical_profile.dart';

enum UserRole {
  client('Cliente', 'CLIENT'),
  reception('Recepción', 'RECEPTION'),
  admin('Administrador', 'ADMIN');

  const UserRole(this.label, this.code);
  final String label;

  /// Valor que usa la API.
  final String code;

  static UserRole parse(String? value) => switch (value) {
    'ADMIN' => UserRole.admin,
    'RECEPTION' => UserRole.reception,
    _ => UserRole.client,
  };
}

class Membership {
  const Membership({
    this.accessUntil,
    this.currentPlanType,
    this.entriesAvailable = 0,
  });

  /// Acceso por tiempo (prueba, mes calendario o pase diario).
  final DateTime? accessUntil;
  final String? currentPlanType;
  final int entriesAvailable;

  bool get hasTimeAccess =>
      accessUntil != null && accessUntil!.isAfter(DateTime.now());
  bool get isActive => hasTimeAccess || entriesAvailable > 0;

  factory Membership.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const Membership();
    final until = json['accessUntil'];
    return Membership(
      accessUntil: until is String ? DateTime.tryParse(until)?.toLocal() : null,
      currentPlanType: json['currentPlanType'] as String?,
      entriesAvailable: (json['entriesAvailable'] as num?)?.toInt() ?? 0,
    );
  }
}

class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.role,
    required this.firstName,
    required this.lastName,
    this.phone,
    this.membership = const Membership(),
    this.profile = const PhysicalProfile(),
    this.blocked = false,
    this.createdAt,
  });

  final String id;
  final String email;
  final UserRole role;
  final String firstName;
  final String lastName;
  final String? phone;
  final Membership membership;
  final PhysicalProfile profile;

  /// Cuenta bloqueada por el administrador.
  final bool blocked;
  final DateTime? createdAt;

  String get fullName => '$firstName $lastName';
  String get initials =>
      '${firstName.isNotEmpty ? firstName[0] : ''}${lastName.isNotEmpty ? lastName[0] : ''}'
          .toUpperCase();
  bool get isStaff => role != UserRole.client;

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: json['id'] as String,
    email: json['email'] as String,
    role: UserRole.parse(json['role'] as String?),
    firstName: json['firstName'] as String? ?? '',
    lastName: json['lastName'] as String? ?? '',
    phone: json['phone'] as String?,
    membership: Membership.fromJson(
      json['membership'] as Map<String, dynamic>?,
    ),
    profile: PhysicalProfile.fromJson(json['profile'] as Map<String, dynamic>?),
    blocked: json['status'] == 'BLOCKED',
    createdAt: json['createdAt'] is String
        ? DateTime.tryParse(json['createdAt'] as String)?.toLocal()
        : null,
  );
}
