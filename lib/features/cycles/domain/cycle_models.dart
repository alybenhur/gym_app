import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../measurements/domain/measurement_models.dart';

/// Qué concluye el informe del ciclo.
enum CycleVerdict {
  tooEarly('TOO_EARLY', 'Aún es pronto', Icons.hourglass_top, AppColors.grey),
  noData('NO_DATA', 'Faltan datos', Icons.edit_note, AppColors.grey),
  lowAdherence(
    'LOW_ADHERENCE',
    'Poca constancia',
    Icons.event_busy,
    AppColors.warning,
  ),
  aboveExpected(
    'ABOVE_EXPECTED',
    'Progreso muy bueno',
    Icons.rocket_launch_outlined,
    AppColors.success,
  ),
  onTrack('ON_TRACK', 'Progresa', Icons.trending_up, AppColors.green),
  stalled('STALLED', 'Estancado', Icons.trending_flat, AppColors.red);

  const CycleVerdict(this.code, this.label, this.icon, this.color);
  final String code;
  final String label;
  final IconData icon;
  final Color color;

  /// Con estos resultados sí se puede comparar una rutina con otra.
  bool get comparable =>
      this == aboveExpected || this == onTrack || this == stalled;

  static CycleVerdict parse(Object? v) =>
      values.firstWhere((x) => x.code == v, orElse: () => noData);
}

enum CycleStatus { active, finished, closed }

CycleStatus _status(Object? v) => switch (v) {
  'CLOSED' => CycleStatus.closed,
  'FINISHED' => CycleStatus.finished,
  _ => CycleStatus.active,
};

DateTime _day(String s) => DateTime.parse(s);

/// Cambio de una medida entre el inicio y el final del ciclo.
class CycleMeasureChange {
  const CycleMeasureChange({
    required this.measure,
    required this.from,
    required this.to,
    required this.change,
    required this.significant,
  });

  final Measure measure;
  final double from;
  final double to;
  final double change;
  final bool significant;

  /// "+1,5 kg" · "Sin cambio"
  String get text {
    if (!significant) return 'Sin cambio';
    final sign = change > 0 ? '+' : '−';
    return '$sign${formatNumber(change.abs())} ${measure.unit}';
  }

  static CycleMeasureChange? fromJson(Map<String, dynamic> json) {
    final m = Measure.values.where((x) => x.key == json['field']).firstOrNull;
    if (m == null) return null;
    return CycleMeasureChange(
      measure: m,
      from: (json['from'] as num).toDouble(),
      to: (json['to'] as num).toDouble(),
      change: (json['change'] as num).toDouble(),
      significant: json['significant'] == true,
    );
  }
}

List<CycleMeasureChange> _changes(Object? v) => [
  for (final c in (v as List? ?? const []))
    ?CycleMeasureChange.fromJson(c as Map<String, dynamic>),
];

/// "+1,2 %" con coma decimal.
String pctText(double v, {int decimals = 1}) {
  final s = v.abs().toStringAsFixed(decimals).replaceAll('.', ',');
  return '${v > 0
      ? '+'
      : v < 0
      ? '−'
      : ''}$s %';
}

class CycleSummary {
  const CycleSummary({
    required this.id,
    required this.name,
    required this.routineNames,
    required this.startDay,
    required this.endDay,
    required this.weeks,
    required this.status,
    required this.weekNumber,
    this.adherencePct,
    this.avgWeeklyPct,
    required this.expectedWeeklyPct,
    this.measureChanges = const [],
    required this.verdict,
  });

  final String id;
  final String name;
  final List<String> routineNames;
  final DateTime startDay;
  final DateTime endDay;
  final int weeks;
  final CycleStatus status;
  final int weekNumber;
  final int? adherencePct;

  /// Mejora media de la fuerza por semana, en %.
  final double? avgWeeklyPct;
  final double expectedWeeklyPct;
  final List<CycleMeasureChange> measureChanges;
  final CycleVerdict verdict;

  bool get isOpen => status != CycleStatus.closed;

  CycleMeasureChange? change(Measure m) =>
      measureChanges.where((c) => c.measure == m).firstOrNull;

  factory CycleSummary.fromJson(Map<String, dynamic> json) => CycleSummary(
    id: json['id'] as String,
    name: json['name'] as String,
    routineNames: (json['routineNames'] as List? ?? const [])
        .whereType<String>()
        .toList(),
    startDay: _day(json['startDay'] as String),
    endDay: _day(json['endDay'] as String),
    weeks: (json['weeks'] as num).toInt(),
    status: _status(json['status']),
    weekNumber: (json['weekNumber'] as num?)?.toInt() ?? 1,
    adherencePct: (json['adherencePct'] as num?)?.toInt(),
    avgWeeklyPct: (json['avgWeeklyPct'] as num?)?.toDouble(),
    expectedWeeklyPct: (json['expectedWeeklyPct'] as num?)?.toDouble() ?? 1,
    measureChanges: _changes(json['measureChanges']),
    verdict: CycleVerdict.parse(json['verdict']),
  );
}

class CycleExerciseStrength {
  const CycleExerciseStrength({
    required this.name,
    this.thumbnailUrl,
    required this.firstKg,
    required this.lastKg,
    required this.changePct,
    required this.weeklyPct,
  });

  final String name;
  final String? thumbnailUrl;
  final double firstKg;
  final double lastKg;
  final double changePct;
  final double weeklyPct;

  factory CycleExerciseStrength.fromJson(Map<String, dynamic> json) =>
      CycleExerciseStrength(
        name: json['name'] as String,
        thumbnailUrl: json['thumbnailUrl'] as String?,
        firstKg: (json['firstKg'] as num).toDouble(),
        lastKg: (json['lastKg'] as num).toDouble(),
        changePct: (json['changePct'] as num).toDouble(),
        weeklyPct: (json['weeklyPct'] as num).toDouble(),
      );
}

class CycleDetail {
  const CycleDetail({
    required this.summary,
    required this.routineIds,
    this.notes,
    required this.sessions,
    required this.plannedSessions,
    required this.daysElapsed,
    required this.exercises,
    required this.message,
    this.bodyReading,
    this.measuresFrom,
    this.measuresTo,
    this.suggestions = const [],
  });

  final CycleSummary summary;
  final List<CycleSuggestion> suggestions;
  final List<String> routineIds;
  final String? notes;
  final int sessions;
  final int plannedSessions;
  final int daysElapsed;
  final List<CycleExerciseStrength> exercises;
  final String message;
  final String? bodyReading;
  final DateTime? measuresFrom;
  final DateTime? measuresTo;

  factory CycleDetail.fromJson(Map<String, dynamic> json) {
    final r = json['report'] as Map<String, dynamic>;
    final adherence = r['adherence'] as Map<String, dynamic>;
    final strength = r['strength'] as Map<String, dynamic>;
    final measures = r['measurements'] as Map<String, dynamic>? ?? const {};
    return CycleDetail(
      summary: CycleSummary.fromJson(json),
      routineIds: (json['routineIds'] as List? ?? const [])
          .whereType<String>()
          .toList(),
      notes: json['notes'] as String?,
      sessions: (adherence['sessions'] as num).toInt(),
      plannedSessions: (adherence['planned'] as num).toInt(),
      daysElapsed: (r['daysElapsed'] as num?)?.toInt() ?? 0,
      exercises: [
        for (final e in (strength['exercises'] as List? ?? const []))
          CycleExerciseStrength.fromJson(e as Map<String, dynamic>),
      ],
      message: r['message'] as String? ?? '',
      bodyReading: r['bodyReading'] as String?,
      measuresFrom: measures['fromDay'] is String
          ? _day(measures['fromDay'] as String)
          : null,
      measuresTo: measures['toDay'] is String
          ? _day(measures['toDay'] as String)
          : null,
      suggestions: [
        for (final s in (json['suggestions'] as List? ?? const []))
          CycleSuggestion.fromJson(s as Map<String, dynamic>),
      ],
    );
  }
}

/// El ciclo comparable con más progreso de fuerza (si hay al menos dos).
String? bestCycleId(List<CycleSummary> cycles) {
  final rated = cycles
      .where((c) => c.verdict.comparable && c.avgWeeklyPct != null)
      .toList();
  if (rated.length < 2) return null;
  rated.sort((a, b) => b.avgWeeklyPct!.compareTo(a.avgWeeklyPct!));
  return rated.first.id;
}

/// Tipo de ajuste que propone el informe del ciclo.
enum SuggestionKind {
  addSet('ADD_SET', Icons.add_circle_outline),
  swap('SWAP', Icons.swap_horiz),
  repRange('REP_RANGE', Icons.tune),
  deload('DELOAD', Icons.battery_charging_full),
  keep('KEEP', Icons.thumb_up_alt_outlined),
  adherence('ADHERENCE', Icons.event_available),
  nutrition('NUTRITION', Icons.restaurant_outlined),
  logWeights('LOG_WEIGHTS', Icons.edit_note);

  const SuggestionKind(this.code, this.icon);
  final String code;
  final IconData icon;

  static SuggestionKind parse(Object? v) =>
      values.firstWhere((x) => x.code == v, orElse: () => repRange);
}

/// Lo que se puede hacer con un toque desde la sugerencia.
sealed class SuggestionAction {
  const SuggestionAction();

  static SuggestionAction? fromJson(Map<String, dynamic>? json) =>
      switch (json?['type']) {
        'ADD_SET' => AddSetAction(
          routineName: json!['routineName'] as String,
          fromSets: (json['fromSets'] as num).toInt(),
          toSets: (json['toSets'] as num).toInt(),
        ),
        'SWAP' => SwapAction(
          routineName: json!['routineName'] as String,
          replacementName: json['replacementName'] as String,
        ),
        'OPEN_TEMPLATES' => const OpenTemplatesAction(),
        _ => null,
      };
}

class AddSetAction extends SuggestionAction {
  const AddSetAction({
    required this.routineName,
    required this.fromSets,
    required this.toSets,
  });
  final String routineName;
  final int fromSets;
  final int toSets;
}

class SwapAction extends SuggestionAction {
  const SwapAction({required this.routineName, required this.replacementName});
  final String routineName;
  final String replacementName;
}

class OpenTemplatesAction extends SuggestionAction {
  const OpenTemplatesAction();
}

class CycleSuggestion {
  const CycleSuggestion({
    required this.id,
    required this.kind,
    required this.title,
    required this.message,
    this.action,
  });

  final String id;
  final SuggestionKind kind;
  final String title;
  final String message;
  final SuggestionAction? action;

  /// Cambia la rutina al aplicarla.
  bool get changesRoutine => action is AddSetAction || action is SwapAction;

  factory CycleSuggestion.fromJson(Map<String, dynamic> json) =>
      CycleSuggestion(
        id: json['id'] as String,
        kind: SuggestionKind.parse(json['kind']),
        title: json['title'] as String,
        message: json['message'] as String,
        action: SuggestionAction.fromJson(
          json['action'] as Map<String, dynamic>?,
        ),
      );
}
