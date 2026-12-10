import '../../auth/domain/app_user.dart';

/// Con qué se autorizó un ingreso.
enum CheckInSource {
  trial('Prueba gratis'),
  monthly('Mensualidad'),
  dayPass('Pase diario'),
  entryPack('Paquete de entradas');

  const CheckInSource(this.label);
  final String label;

  static CheckInSource? parse(Object? value) => switch (value) {
    'TRIAL' => CheckInSource.trial,
    'MONTHLY' => CheckInSource.monthly,
    'DAY_PASS' => CheckInSource.dayPass,
    'ENTRY_PACK' => CheckInSource.entryPack,
    _ => null,
  };
}

/// Resultado del escaneo que ve recepción.
enum CheckInCode {
  allowed,
  alreadyCheckedIn,
  noAccess,
  accountBlocked;

  static CheckInCode parse(Object? value) => switch (value) {
    'ALLOWED' => CheckInCode.allowed,
    'ALREADY_CHECKED_IN' => CheckInCode.alreadyCheckedIn,
    'ACCOUNT_BLOCKED' => CheckInCode.accountBlocked,
    _ => CheckInCode.noAccess,
  };
}

class CheckInPerson {
  const CheckInPerson({
    required this.id,
    required this.firstName,
    required this.lastName,
    this.phone,
  });

  final String id;
  final String firstName;
  final String lastName;
  final String? phone;

  String get fullName => '$firstName $lastName'.trim();

  /// Como cliente (para preseleccionarlo al registrar un pago).
  AppUser asClient() => AppUser(
    id: id,
    email: '',
    role: UserRole.client,
    firstName: firstName,
    lastName: lastName,
    phone: phone,
  );
  String get initials =>
      '${firstName.isNotEmpty ? firstName[0] : ''}${lastName.isNotEmpty ? lastName[0] : ''}'
          .toUpperCase();

  factory CheckInPerson.fromJson(Map<String, dynamic> json) => CheckInPerson(
    id: json['id'] as String,
    firstName: json['firstName'] as String? ?? '',
    lastName: json['lastName'] as String? ?? '',
    phone: json['phone'] as String?,
  );
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

class CheckInResult {
  const CheckInResult({
    required this.allowed,
    required this.code,
    required this.message,
    required this.person,
    this.source,
    this.checkedInAt,
    this.accessUntil,
    this.entriesRemaining = 0,
  });

  final bool allowed;
  final CheckInCode code;
  final String message;
  final CheckInPerson person;
  final CheckInSource? source;
  final DateTime? checkedInAt;
  final DateTime? accessUntil;
  final int entriesRemaining;

  factory CheckInResult.fromJson(Map<String, dynamic> json) => CheckInResult(
    allowed: json['allowed'] == true,
    code: CheckInCode.parse(json['code']),
    message: json['message'] as String? ?? '',
    person: CheckInPerson.fromJson(json['user'] as Map<String, dynamic>),
    source: CheckInSource.parse(json['source']),
    checkedInAt: _date(json['checkedInAt']),
    accessUntil: _date(json['accessUntil']),
    entriesRemaining: (json['entriesRemaining'] as num?)?.toInt() ?? 0,
  );
}

class CheckInEntry {
  const CheckInEntry({
    required this.id,
    required this.checkedInAt,
    required this.isManual,
    this.source,
    this.person,
  });

  final String id;
  final DateTime checkedInAt;
  final bool isManual;
  final CheckInSource? source;
  final CheckInPerson? person;

  factory CheckInEntry.fromJson(Map<String, dynamic> json) => CheckInEntry(
    id: json['id'] as String,
    checkedInAt: _date(json['checkedInAt']) ?? DateTime.now(),
    isManual: json['method'] == 'MANUAL',
    source: CheckInSource.parse(json['source']),
    person: json['user'] is Map<String, dynamic>
        ? CheckInPerson.fromJson(json['user'] as Map<String, dynamic>)
        : null,
  );
}

class QrToken {
  const QrToken(this.token, this.expiresIn);

  final String token;

  /// Segundos de vigencia.
  final int expiresIn;

  factory QrToken.fromJson(Map<String, dynamic> json) =>
      QrToken(json['token'] as String, (json['expiresIn'] as num).toInt());
}
