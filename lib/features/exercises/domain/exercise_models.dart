import 'package:flutter/material.dart';

/// Categorías del catálogo, en el mismo orden que la API.
enum MuscleGroup {
  chest('CHEST', 'Pecho', Icons.sports_gymnastics),
  back('BACK', 'Espalda', Icons.rowing),
  shoulders('SHOULDERS', 'Hombros', Icons.accessibility_new),
  biceps('BICEPS', 'Bíceps', Icons.fitness_center),
  triceps('TRICEPS', 'Tríceps', Icons.front_hand_outlined),
  forearms('FOREARMS', 'Antebrazos', Icons.back_hand_outlined),
  quadriceps('QUADRICEPS', 'Cuádriceps', Icons.directions_walk),
  hamstrings('HAMSTRINGS', 'Femorales', Icons.directions_run),
  glutes('GLUTES', 'Glúteos', Icons.airline_seat_legroom_extra),
  calves('CALVES', 'Pantorrillas', Icons.hiking),
  core('CORE', 'Abdomen y core', Icons.self_improvement),
  cardio('CARDIO', 'Cardio', Icons.monitor_heart_outlined);

  const MuscleGroup(this.code, this.label, this.icon);
  final String code;
  final String label;
  final IconData icon;

  static MuscleGroup? parse(Object? value) {
    for (final g in values) {
      if (g.code == value) return g;
    }
    return null;
  }
}

enum Equipment {
  bodyweight('BODYWEIGHT', 'Peso corporal'),
  barbell('BARBELL', 'Barra'),
  dumbbell('DUMBBELL', 'Mancuernas'),
  kettlebell('KETTLEBELL', 'Pesa rusa'),
  machine('MACHINE', 'Máquina'),
  cable('CABLE', 'Polea'),
  band('BAND', 'Banda elástica'),
  bench('BENCH', 'Banco'),
  pullUpBar('PULL_UP_BAR', 'Barra fija');

  const Equipment(this.code, this.label);
  final String code;
  final String label;

  static Equipment? parse(Object? value) {
    for (final e in values) {
      if (e.code == value) return e;
    }
    return null;
  }
}

enum Difficulty {
  beginner('BEGINNER', 'Principiante'),
  intermediate('INTERMEDIATE', 'Intermedio'),
  advanced('ADVANCED', 'Avanzado');

  const Difficulty(this.code, this.label);
  final String code;
  final String label;

  static Difficulty parse(Object? value) => values.firstWhere(
    (d) => d.code == value,
    orElse: () => Difficulty.beginner,
  );
}

/// Lesiones (las mismas del perfil físico).
const injuryLabels = {
  'LOWER_BACK': 'Zona lumbar',
  'KNEE': 'Rodilla',
  'SHOULDER': 'Hombro',
  'WRIST': 'Muñeca',
  'ELBOW': 'Codo',
  'ANKLE': 'Tobillo',
  'HIP': 'Cadera',
  'NECK': 'Cuello',
};

List<String> _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];

class MuscleRef {
  const MuscleRef({required this.id, required this.name, required this.slug});
  final String id;
  final String name;
  final String slug;

  factory MuscleRef.fromJson(Map<String, dynamic> json) => MuscleRef(
    id: json['id'] as String,
    name: json['name'] as String,
    slug: json['slug'] as String,
  );
}

class Muscle {
  const Muscle({
    this.id = '',
    required this.name,
    required this.slug,
    this.group,
    this.description,
    this.functions = const [],
  });

  final String id;
  final String name;
  final String slug;
  final MuscleGroup? group;
  final String? description;
  final List<String> functions;

  factory Muscle.fromJson(Map<String, dynamic> json) => Muscle(
    id: json['id'] as String? ?? '',
    name: json['name'] as String,
    slug: json['slug'] as String,
    group: MuscleGroup.parse(json['group']),
    description: json['description'] as String?,
    functions: _strings(json['functions']),
  );
}

class GroupCount {
  const GroupCount(this.group, this.count);
  final MuscleGroup group;
  final int count;
}

class ExerciseSummary {
  const ExerciseSummary({
    required this.id,
    required this.name,
    required this.group,
    required this.difficulty,
    this.equipment = const [],
    this.byTime = false,
    this.primaryMuscles = const [],
    this.hasAnimation = false,
    this.animationUrl,
    this.thumbnailUrl,
    this.active = true,
  });

  final String id;
  final String name;
  final MuscleGroup? group;
  final Difficulty difficulty;
  final List<Equipment> equipment;

  /// Se cuenta por tiempo (plancha, cardio) en lugar de repeticiones.
  final bool byTime;
  final List<MuscleRef> primaryMuscles;
  final bool hasAnimation;

  /// MP4 en Cloudinary que se reproduce en bucle (null si no hay animación).
  final String? animationUrl;
  final String? thumbnailUrl;
  final bool active;

  factory ExerciseSummary.fromJson(Map<String, dynamic> json) =>
      ExerciseSummary(
        id: json['id'] as String,
        name: json['name'] as String,
        group: MuscleGroup.parse(json['muscleGroup']),
        difficulty: Difficulty.parse(json['difficulty']),
        equipment: _strings(
          json['equipment'],
        ).map(Equipment.parse).whereType<Equipment>().toList(),
        byTime: json['mode'] == 'TIME',
        primaryMuscles: [
          for (final m in (json['primaryMuscles'] as List? ?? const []))
            MuscleRef.fromJson(m as Map<String, dynamic>),
        ],
        hasAnimation: json['hasAnimation'] == true,
        animationUrl:
            (json['animation'] as Map<String, dynamic>?)?['url'] as String?,
        thumbnailUrl:
            (json['animation'] as Map<String, dynamic>?)?['thumbnailUrl']
                as String?,
        active: json['active'] != false,
      );
}

class ExerciseDetail extends ExerciseSummary {
  const ExerciseDetail({
    required super.id,
    required super.name,
    required super.group,
    required super.difficulty,
    super.equipment,
    super.byTime,
    super.primaryMuscles,
    super.hasAnimation,
    super.animationUrl,
    super.thumbnailUrl,
    super.active,
    this.description,
    this.instructions = const [],
    this.commonMistakes = const [],
    this.tips = const [],
    this.secondaryMuscles = const [],
    this.contraindications = const [],
    this.contraindicationCodes = const [],
    this.kind = ExerciseKind.compound,
  });

  final String? description;
  final List<String> instructions;
  final List<String> commonMistakes;
  final List<String> tips;
  final List<MuscleRef> secondaryMuscles;

  /// Etiquetas en español de las lesiones con las que no se recomienda.
  final List<String> contraindications;

  /// Códigos de la API (LOWER_BACK, KNEE…), para el editor.
  final List<String> contraindicationCodes;
  final ExerciseKind kind;

  factory ExerciseDetail.fromJson(Map<String, dynamic> json) {
    final base = ExerciseSummary.fromJson(json);
    return ExerciseDetail(
      id: base.id,
      name: base.name,
      group: base.group,
      difficulty: base.difficulty,
      equipment: base.equipment,
      byTime: base.byTime,
      primaryMuscles: base.primaryMuscles,
      hasAnimation: base.hasAnimation,
      animationUrl: base.animationUrl,
      thumbnailUrl: base.thumbnailUrl,
      active: base.active,
      description: json['description'] as String?,
      instructions: _strings(json['instructions']),
      commonMistakes: _strings(json['commonMistakes']),
      tips: _strings(json['tips']),
      secondaryMuscles: [
        for (final m in (json['secondaryMuscles'] as List? ?? const []))
          MuscleRef.fromJson(m as Map<String, dynamic>),
      ],
      contraindications: _strings(
        json['contraindications'],
      ).map((c) => injuryLabels[c] ?? c).toList(),
      contraindicationCodes: _strings(json['contraindications']),
      kind: ExerciseKind.parse(json['category']),
    );
  }
}

/// Tipo de ejercicio (en la API: category).
enum ExerciseKind {
  compound('COMPOUND', 'Compuesto'),
  isolation('ISOLATION', 'Aislamiento'),
  cardio('CARDIO', 'Cardio'),
  mobility('MOBILITY', 'Movilidad');

  const ExerciseKind(this.code, this.label);
  final String code;
  final String label;

  static ExerciseKind parse(Object? value) => values.firstWhere(
    (k) => k.code == value,
    orElse: () => ExerciseKind.compound,
  );
}
