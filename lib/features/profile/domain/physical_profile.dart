/// Datos físicos del cliente que usa el motor de rutinas.
library;

enum Sex {
  male('Hombre', 'M'),
  female('Mujer', 'F'),
  other('Otro', 'OTHER');

  const Sex(this.label, this.code);
  final String label;
  final String code;

  static Sex? parse(Object? code) =>
      values.where((s) => s.code == code).firstOrNull;
}

enum TrainingLevel {
  beginner(
    'Principiante',
    'BEGINNER',
    'Estoy empezando o llevo menos de 6 meses entrenando',
  ),
  intermediate(
    'Intermedio',
    'INTERMEDIATE',
    'Entreno con constancia desde hace 6 meses a 2 años',
  ),
  advanced(
    'Avanzado',
    'ADVANCED',
    'Llevo más de 2 años entrenando y domino la técnica',
  );

  const TrainingLevel(this.label, this.code, this.description);
  final String label;
  final String code;
  final String description;

  static TrainingLevel? parse(Object? code) =>
      values.where((l) => l.code == code).firstOrNull;
}

enum TrainingGoal {
  hypertrophy('Ganar músculo', 'HYPERTROPHY', 'Aumentar masa muscular'),
  strength('Ganar fuerza', 'STRENGTH', 'Levantar más peso con buena técnica'),
  endurance(
    'Resistencia',
    'ENDURANCE',
    'Aguantar más tiempo y recuperarme rápido',
  ),
  fatLoss('Bajar grasa', 'FAT_LOSS', 'Perder peso conservando el músculo'),
  generalFitness(
    'Estar en forma',
    'GENERAL_FITNESS',
    'Sentirme bien, con energía y salud',
  );

  const TrainingGoal(this.label, this.code, this.description);
  final String label;
  final String code;
  final String description;

  static TrainingGoal? parse(Object? code) =>
      values.where((g) => g.code == code).firstOrNull;
}

class PhysicalProfile {
  const PhysicalProfile({
    this.birthDate,
    this.sex,
    this.weightKg,
    this.heightCm,
    this.level,
    this.goal,
    this.injuries = const [],
    this.daysPerWeek,
    this.minutesPerSession,
  });

  final DateTime? birthDate;
  final Sex? sex;
  final double? weightKg;
  final int? heightCm;
  final TrainingLevel? level;
  final TrainingGoal? goal;

  /// Códigos de lesión (ver `injuryLabels`).
  final List<String> injuries;
  final int? daysPerWeek;
  final int? minutesPerSession;

  /// Mismos campos obligatorios que exige el servidor (las lesiones son opcionales).
  bool get isComplete =>
      birthDate != null &&
      sex != null &&
      weightKg != null &&
      heightCm != null &&
      level != null &&
      goal != null &&
      daysPerWeek != null &&
      minutesPerSession != null;

  int? ageOn(DateTime today) {
    final b = birthDate;
    if (b == null) return null;
    var age = today.year - b.year;
    if (today.month < b.month ||
        (today.month == b.month && today.day < b.day)) {
      age--;
    }
    return age;
  }

  int? get age => ageOn(DateTime.now());

  /// Índice de masa corporal (kg/m²).
  double? get bmi {
    final w = weightKg, h = heightCm;
    if (w == null || h == null) return null;
    final m = h / 100;
    return w / (m * m);
  }

  factory PhysicalProfile.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PhysicalProfile();
    final birth = json['birthDate'];
    return PhysicalProfile(
      // Se guarda como fecha a mediodía UTC; solo importa el día.
      birthDate: birth is String ? _dateOnly(DateTime.tryParse(birth)) : null,
      sex: Sex.parse(json['sex']),
      weightKg: (json['weightKg'] as num?)?.toDouble(),
      heightCm: (json['heightCm'] as num?)?.toInt(),
      level: TrainingLevel.parse(json['level']),
      goal: TrainingGoal.parse(json['goal']),
      injuries: json['injuries'] is List
          ? (json['injuries'] as List).whereType<String>().toList()
          : const [],
      daysPerWeek: (json['daysPerWeek'] as num?)?.toInt(),
      minutesPerSession: (json['minutesPerSession'] as num?)?.toInt(),
    );
  }

  /// Cuerpo para `PATCH /users/me/profile`.
  Map<String, dynamic> toJson() => {
    if (birthDate != null) 'birthDate': formatDate(birthDate!),
    if (sex != null) 'sex': sex!.code,
    if (weightKg != null) 'weightKg': weightKg,
    if (heightCm != null) 'heightCm': heightCm,
    if (level != null) 'level': level!.code,
    if (goal != null) 'goal': goal!.code,
    'injuries': injuries,
    if (daysPerWeek != null) 'daysPerWeek': daysPerWeek,
    if (minutesPerSession != null) 'minutesPerSession': minutesPerSession,
  };

  static DateTime? _dateOnly(DateTime? d) => d == null
      ? null
      : DateTime(d.toUtc().year, d.toUtc().month, d.toUtc().day);

  /// AAAA-MM-DD
  static String formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
