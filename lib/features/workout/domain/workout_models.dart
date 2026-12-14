import '../../routines/domain/routine_models.dart';

/// Una serie registrada (lo que se guarda en el servidor).
class SetLog {
  const SetLog({this.reps, this.weightKg, this.durationSec, this.done = false});

  final int? reps;
  final double? weightKg;
  final int? durationSec;
  final bool done;

  factory SetLog.fromJson(Map<String, dynamic> json) => SetLog(
    reps: (json['reps'] as num?)?.toInt(),
    weightKg: (json['weightKg'] as num?)?.toDouble(),
    durationSec: (json['durationSec'] as num?)?.toInt(),
    done: json['done'] == true,
  );

  Map<String, dynamic> toJson() => {
    'reps': ?reps,
    'weightKg': ?weightKg,
    'durationSec': ?durationSec,
    'done': done,
  };
}

class EntryLog {
  const EntryLog({
    required this.exerciseId,
    this.exerciseName = '',
    this.sets = const [],
  });

  final String exerciseId;
  final String exerciseName;
  final List<SetLog> sets;

  factory EntryLog.fromJson(Map<String, dynamic> json) => EntryLog(
    exerciseId: json['exerciseId'] as String,
    exerciseName: json['exerciseName'] as String? ?? '',
    sets: [
      for (final s in (json['sets'] as List? ?? const []))
        SetLog.fromJson(s as Map<String, dynamic>),
    ],
  );

  Map<String, dynamic> toJson() => {
    'exerciseId': exerciseId,
    'sets': sets.map((s) => s.toJson()).toList(),
  };
}

/// Sesión terminada, tal como la devuelve el servidor.
class WorkoutLog {
  const WorkoutLog({
    required this.id,
    this.routineId,
    this.routineName,
    this.startedAt,
    this.finishedAt,
    required this.durationMin,
    this.perceivedEffort,
    required this.completedSets,
    required this.totalSets,
    this.entries = const [],
  });

  final String id;
  final String? routineId;
  final String? routineName;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final int durationMin;
  final int? perceivedEffort;
  final int completedSets;
  final int totalSets;
  final List<EntryLog> entries;

  factory WorkoutLog.fromJson(Map<String, dynamic> json) => WorkoutLog(
    id: json['id'] as String,
    routineId: json['routineId'] as String?,
    routineName: json['routineName'] as String?,
    startedAt: _date(json['startedAt']),
    finishedAt: _date(json['finishedAt']),
    durationMin: (json['durationMin'] as num).toInt(),
    perceivedEffort: (json['perceivedEffort'] as num?)?.toInt(),
    completedSets: (json['completedSets'] as num).toInt(),
    totalSets: (json['totalSets'] as num).toInt(),
    entries: [
      for (final e in (json['entries'] as List? ?? const []))
        EntryLog.fromJson(e as Map<String, dynamic>),
    ],
  );

  EntryLog? entryFor(String exerciseId) =>
      entries.where((e) => e.exerciseId == exerciseId).firstOrNull;
}

DateTime? _date(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;

/// Sesiones y minutos de una semana (empieza el lunes).
class WeekStat {
  const WeekStat({
    required this.start,
    required this.sessions,
    required this.minutes,
  });

  final DateTime start;
  final int sessions;
  final int minutes;

  factory WeekStat.fromJson(Map<String, dynamic> json) => WeekStat(
    start: DateTime.parse(json['start'] as String),
    sessions: (json['sessions'] as num).toInt(),
    minutes: (json['minutes'] as num).toInt(),
  );
}

class WorkoutStats {
  const WorkoutStats({
    this.weeks = const [],
    this.weekSessions = 0,
    this.weekGoal,
    this.monthSessions = 0,
    this.monthMinutes = 0,
    this.monthSets = 0,
    this.totalSessions = 0,
    this.totalMinutes = 0,
  });

  /// De la más antigua a la actual.
  final List<WeekStat> weeks;
  final int weekSessions;

  /// Días por semana del perfil (null si no lo ha llenado).
  final int? weekGoal;
  final int monthSessions;
  final int monthMinutes;
  final int monthSets;
  final int totalSessions;
  final int totalMinutes;

  factory WorkoutStats.fromJson(Map<String, dynamic> json) {
    final week = json['thisWeek'] as Map<String, dynamic>? ?? const {};
    final month = json['thisMonth'] as Map<String, dynamic>? ?? const {};
    final total = json['total'] as Map<String, dynamic>? ?? const {};
    int n(Map<String, dynamic> m, String k) => (m[k] as num?)?.toInt() ?? 0;
    return WorkoutStats(
      weeks: [
        for (final w in (json['weeks'] as List? ?? const []))
          WeekStat.fromJson(w as Map<String, dynamic>),
      ],
      weekSessions: n(week, 'sessions'),
      weekGoal: (week['goal'] as num?)?.toInt(),
      monthSessions: n(month, 'sessions'),
      monthMinutes: n(month, 'minutes'),
      monthSets: n(month, 'completedSets'),
      totalSessions: n(total, 'sessions'),
      totalMinutes: n(total, 'minutes'),
    );
  }
}

/// Serie en curso dentro del modo entrenamiento.
class SetDraft {
  SetDraft({this.reps, this.weightKg, this.durationSec, this.done = false});

  int? reps;
  double? weightKg;
  int? durationSec;
  bool done;

  SetLog toLog() => SetLog(
    reps: reps,
    weightKg: weightKg,
    durationSec: durationSec,
    done: done,
  );
}

/// Ejercicio en curso: la prescripción y las series que se van marcando.
class ExerciseDraft {
  ExerciseDraft(this.item, this.sets);

  final RoutineItem item;
  final List<SetDraft> sets;

  ItemPrescription get prescription => item.prescription;
  bool get byTime => prescription.byTime;
  int get doneCount => sets.where((s) => s.done).length;
  bool get finished => sets.every((s) => s.done);

  /// Series según la prescripción, con lo de la última vez precargado:
  /// mismas repeticiones y peso por número de serie (o el último conocido).
  factory ExerciseDraft.fromRoutine(RoutineItem item, EntryLog? last) {
    final p = item.prescription;
    final previous = last?.sets ?? const <SetLog>[];
    double? lastWeight;
    return ExerciseDraft(item, [
      for (var i = 0; i < p.sets; i++)
        () {
          final prev = i < previous.length ? previous[i] : null;
          lastWeight =
              prev?.weightKg ?? lastWeight ?? previous.lastOrNull?.weightKg;
          return SetDraft(
            reps: p.byTime ? null : (prev?.reps ?? p.repsMax),
            weightKg: p.byTime ? null : lastWeight,
            durationSec: p.byTime ? (prev?.durationSec ?? p.durationSec) : null,
          );
        }(),
    ]);
  }

  EntryLog toLog() => EntryLog(
    exerciseId: item.exerciseId,
    sets: sets.map((s) => s.toLog()).toList(),
  );
}

/// Toda la sesión: arma los ejercicios desde la rutina (sin los bloqueados).
class WorkoutSession {
  WorkoutSession(this.routine, this.exercises, this.startedAt);

  final RoutineDetail routine;
  final List<ExerciseDraft> exercises;
  final DateTime startedAt;

  factory WorkoutSession.start(
    RoutineDetail routine,
    WorkoutLog? last,
    DateTime now,
  ) => WorkoutSession(routine, [
    // Mismo orden que el detalle: agrupado por grupo muscular.
    for (final i in groupedByMuscle(routine.items, (i) => i.exercise?.group))
      if (i.exercise != null && !i.prescription.blocked)
        ExerciseDraft.fromRoutine(i, last?.entryFor(i.exerciseId)),
  ], now);

  int get totalSets => exercises.fold(0, (n, e) => n + e.sets.length);
  int get doneSets => exercises.fold(0, (n, e) => n + e.doneCount);

  Map<String, dynamic> toJson({
    required DateTime finishedAt,
    int? perceivedEffort,
  }) => {
    'routineId': routine.id,
    'startedAt': startedAt.toUtc().toIso8601String(),
    'finishedAt': finishedAt.toUtc().toIso8601String(),
    'perceivedEffort': ?perceivedEffort,
    'entries': exercises.map((e) => e.toLog().toJson()).toList(),
  };
}

/// Mejor 1RM estimado de una semana en un ejercicio.
class StrengthPoint {
  const StrengthPoint({
    required this.week,
    required this.e1rmKg,
    required this.weightKg,
    required this.reps,
  });

  /// Lunes de la semana.
  final DateTime week;
  final double e1rmKg;

  /// La serie que dio ese valor.
  final double weightKg;
  final int reps;

  factory StrengthPoint.fromJson(Map<String, dynamic> json) {
    final d = (json['week'] as String).split('-').map(int.parse).toList();
    return StrengthPoint(
      week: DateTime(d[0], d[1], d[2]),
      e1rmKg: (json['e1rmKg'] as num).toDouble(),
      weightKg: (json['weightKg'] as num).toDouble(),
      reps: (json['reps'] as num).toInt(),
    );
  }
}

class ExerciseStrength {
  const ExerciseStrength({
    required this.exerciseId,
    required this.name,
    this.thumbnailUrl,
    required this.sessions,
    required this.points,
    this.changePct,
  });

  final String exerciseId;
  final String name;
  final String? thumbnailUrl;
  final int sessions;
  final List<StrengthPoint> points;

  /// Cambio entre la primera y la última semana con datos, en %.
  final double? changePct;

  /// Cambios menores a este porcentaje se muestran como "estable".
  static const stablePct = 2.5;

  factory ExerciseStrength.fromJson(Map<String, dynamic> json) =>
      ExerciseStrength(
        exerciseId: json['exerciseId'] as String,
        name: json['name'] as String,
        thumbnailUrl: json['thumbnailUrl'] as String?,
        sessions: (json['sessions'] as num).toInt(),
        points: [
          for (final p in (json['points'] as List? ?? const []))
            StrengthPoint.fromJson(p as Map<String, dynamic>),
        ],
        changePct: (json['changePct'] as num?)?.toDouble(),
      );
}

class StrengthReport {
  const StrengthReport({required this.maxReps, required this.exercises});

  final int maxReps;
  final List<ExerciseStrength> exercises;

  factory StrengthReport.fromJson(Map<String, dynamic> json) => StrengthReport(
    maxReps: (json['maxReps'] as num?)?.toInt() ?? 10,
    exercises: [
      for (final e in (json['exercises'] as List? ?? const []))
        ExerciseStrength.fromJson(e as Map<String, dynamic>),
    ],
  );
}
