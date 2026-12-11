import '../../exercises/domain/exercise_models.dart';

/// Días de la semana como los usa la API: 1 = lunes … 7 = domingo.
const weekdayShort = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
const weekdayNames = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

/// "Lun, Jue" o "Sin días fijos".
String daysText(List<int> days) => days.isEmpty
    ? 'Sin días fijos'
    : days.map((d) => weekdayNames[d - 1].substring(0, 3)).join(', ');

List<int> _ints(Object? v) =>
    v is List ? v.whereType<num>().map((n) => n.toInt()).toList() : const [];

List<String> _strings(Object? v) =>
    v is List ? v.whereType<String>().toList() : const [];

/// Ajuste manual del cliente sobre lo calculado.
class RoutineOverride {
  const RoutineOverride({
    this.sets,
    this.repsMin,
    this.repsMax,
    this.durationSec,
    this.restSec,
  });

  final int? sets;
  final int? repsMin;
  final int? repsMax;
  final int? durationSec;
  final int? restSec;

  bool get isEmpty =>
      sets == null && repsMin == null && durationSec == null && restSec == null;

  factory RoutineOverride.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const RoutineOverride();
    final reps = _ints(json['repsRange']);
    return RoutineOverride(
      sets: (json['sets'] as num?)?.toInt(),
      repsMin: reps.length == 2 ? reps[0] : null,
      repsMax: reps.length == 2 ? reps[1] : null,
      durationSec: (json['durationSec'] as num?)?.toInt(),
      restSec: (json['restSec'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
    if (sets != null) 'sets': sets,
    if (repsMin != null && repsMax != null) 'repsRange': [repsMin, repsMax],
    if (durationSec != null) 'durationSec': durationSec,
    if (restSec != null) 'restSec': restSec,
  };
}

/// Lo que calculó el motor para un ejercicio.
class ItemPrescription {
  const ItemPrescription({
    required this.sets,
    this.repsMin,
    this.repsMax,
    this.durationSec,
    required this.restSec,
    this.tempo = const [],
    required this.estimatedSec,
    this.warnings = const [],
    this.blocked = false,
    this.customized = false,
  });

  final int sets;
  final int? repsMin;
  final int? repsMax;
  final int? durationSec;
  final int restSec;

  /// Segundos de bajada, pausa y subida.
  final List<int> tempo;
  final int estimatedSec;
  final List<String> warnings;
  final bool blocked;
  final bool customized;

  bool get byTime => durationSec != null;

  /// "4 × 8–12" · "3 × 40 s" · "1 × 15 min"
  String get volumeText {
    if (durationSec case final d?) {
      final dur = d >= 120 && d % 60 == 0 ? '${d ~/ 60} min' : '$d s';
      return '$sets × $dur';
    }
    final reps = repsMin == repsMax ? '$repsMin' : '$repsMin–$repsMax';
    return '$sets × $reps';
  }

  String get restText => restSec == 0 ? 'Sin descanso' : 'Descanso $restSec s';

  String? get tempoText =>
      tempo.length == 3 && !byTime ? 'Ritmo ${tempo.join('-')}' : null;

  factory ItemPrescription.fromJson(Map<String, dynamic> json) {
    final reps = _ints(json['repsRange']);
    return ItemPrescription(
      sets: (json['sets'] as num).toInt(),
      repsMin: reps.length == 2 ? reps[0] : null,
      repsMax: reps.length == 2 ? reps[1] : null,
      durationSec: (json['durationSec'] as num?)?.toInt(),
      restSec: (json['restSec'] as num).toInt(),
      tempo: _ints(json['tempo']),
      estimatedSec: (json['estimatedSec'] as num?)?.toInt() ?? 0,
      warnings: _strings(json['warnings']),
      blocked: json['blocked'] == true,
      customized: json['customized'] == true,
    );
  }
}

/// Resultado de la vista previa (o de la rutina guardada).
class RoutinePlan {
  const RoutinePlan({
    required this.exercises,
    required this.warmupMin,
    required this.estimatedTotalMin,
    required this.availableMin,
    required this.fitsTime,
    this.adjustments = const [],
  });

  /// En el mismo orden en que se enviaron.
  final List<ItemPrescription> exercises;
  final int warmupMin;
  final int estimatedTotalMin;
  final int availableMin;
  final bool fitsTime;
  final List<String> adjustments;

  factory RoutinePlan.fromJson(Map<String, dynamic> json) => RoutinePlan(
    exercises: [
      for (final e in (json['exercises'] as List? ?? const []))
        ItemPrescription.fromJson(e as Map<String, dynamic>),
    ],
    warmupMin: (json['warmupMin'] as num?)?.toInt() ?? 0,
    estimatedTotalMin: (json['estimatedTotalMin'] as num).toInt(),
    availableMin: (json['availableMin'] as num).toInt(),
    fitsTime: json['fitsTime'] == true,
    adjustments: _strings(json['adjustments']),
  );
}

class RoutineSummary {
  const RoutineSummary({
    required this.id,
    required this.name,
    this.daysOfWeek = const [],
    required this.exerciseCount,
    required this.estimatedTotalMin,
    this.fitsTime = true,
    this.thumbnails = const [],
    this.muscleGroups = const [],
  });

  final String id;
  final String name;
  final List<int> daysOfWeek;

  /// Grupos musculares de la rutina, en orden.
  final List<MuscleGroup> muscleGroups;
  final int exerciseCount;
  final int estimatedTotalMin;
  final bool fitsTime;
  final List<String> thumbnails;

  factory RoutineSummary.fromJson(Map<String, dynamic> json) => RoutineSummary(
    id: json['id'] as String,
    name: json['name'] as String,
    daysOfWeek: _ints(json['daysOfWeek']),
    exerciseCount: (json['exerciseCount'] as num).toInt(),
    estimatedTotalMin: (json['estimatedTotalMin'] as num).toInt(),
    fitsTime: json['fitsTime'] != false,
    thumbnails: _strings(json['thumbnails']),
    muscleGroups: _strings(
      json['muscleGroups'],
    ).map(MuscleGroup.parse).whereType<MuscleGroup>().toList(),
  );
}

class RoutineItem {
  const RoutineItem({
    required this.exerciseId,
    this.exercise,
    this.override = const RoutineOverride(),
    required this.prescription,
  });

  final String exerciseId;

  /// null si el ejercicio ya no existe en el catálogo.
  final ExerciseSummary? exercise;
  final RoutineOverride override;
  final ItemPrescription prescription;

  factory RoutineItem.fromJson(Map<String, dynamic> json) => RoutineItem(
    exerciseId: json['exerciseId'] as String,
    exercise: json['exercise'] is Map<String, dynamic>
        ? ExerciseSummary.fromJson(json['exercise'] as Map<String, dynamic>)
        : null,
    override: RoutineOverride.fromJson(
      json['override'] as Map<String, dynamic>?,
    ),
    prescription: ItemPrescription.fromJson(
      json['prescription'] as Map<String, dynamic>,
    ),
  );
}

class RoutineDetail {
  const RoutineDetail({
    required this.id,
    required this.name,
    this.daysOfWeek = const [],
    this.notes,
    this.items = const [],
    required this.warmupMin,
    required this.estimatedTotalMin,
    required this.availableMin,
    required this.fitsTime,
    this.adjustments = const [],
    this.outdated = false,
  });

  final String id;
  final String name;
  final List<int> daysOfWeek;
  final String? notes;
  final List<RoutineItem> items;
  final int warmupMin;
  final int estimatedTotalMin;
  final int availableMin;
  final bool fitsTime;
  final List<String> adjustments;

  /// El perfil o las reglas cambiaron: conviene recalcular.
  final bool outdated;

  factory RoutineDetail.fromJson(Map<String, dynamic> json) => RoutineDetail(
    id: json['id'] as String,
    name: json['name'] as String,
    daysOfWeek: _ints(json['daysOfWeek']),
    notes: json['notes'] as String?,
    items: [
      for (final i in (json['items'] as List? ?? const []))
        RoutineItem.fromJson(i as Map<String, dynamic>),
    ],
    warmupMin: (json['warmupMin'] as num?)?.toInt() ?? 0,
    estimatedTotalMin: (json['estimatedTotalMin'] as num).toInt(),
    availableMin: (json['availableMin'] as num).toInt(),
    fitsTime: json['fitsTime'] != false,
    adjustments: _strings(json['adjustments']),
    outdated: json['outdated'] == true,
  );
}

/// Un ejercicio dentro del constructor (antes de guardar).
class DraftItem {
  const DraftItem(this.exercise, [this.override = const RoutineOverride()]);

  final ExerciseSummary exercise;
  final RoutineOverride override;

  Map<String, dynamic> toJson() => {
    'exerciseId': exercise.id,
    if (!override.isEmpty) 'override': override.toJson(),
  };
}

/// Reordena para que los ejercicios de un mismo grupo muscular queden juntos.
/// Los grupos van en el orden en que aparecen por primera vez y, dentro de
/// cada grupo, se respeta el orden original. Los ejercicios sin grupo
/// (retirados del catálogo) van al final.
List<T> groupedByMuscle<T>(List<T> items, MuscleGroup? Function(T) groupOf) => [
  for (final s in muscleSections(items, groupOf)) ...s.items,
];

/// Secciones por grupo muscular, en el orden de [groupedByMuscle].
List<MuscleSection<T>> muscleSections<T>(
  List<T> items,
  MuscleGroup? Function(T) groupOf,
) {
  final order = <MuscleGroup?>[];
  final byGroup = <MuscleGroup?, List<T>>{};
  for (final item in items) {
    final g = groupOf(item);
    if (!byGroup.containsKey(g)) order.add(g);
    (byGroup[g] ??= []).add(item);
  }
  // Sin grupo, siempre al final.
  if (order.remove(null)) order.add(null);
  return [for (final g in order) MuscleSection(g, byGroup[g]!)];
}

class MuscleSection<T> {
  const MuscleSection(this.group, this.items);

  /// null: ejercicios que ya no están en el catálogo.
  final MuscleGroup? group;
  final List<T> items;

  String get label => group?.label ?? 'Otros';
}
