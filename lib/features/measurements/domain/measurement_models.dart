import 'dart:ui';

/// Medidas que se registran. [noise] es el cambio mínimo que se considera
/// real: la cinta métrica y el peso del día varían por sí solos.
enum Measure {
  weight(
    key: 'weightKg',
    label: 'Peso',
    unit: 'kg',
    min: 20,
    max: 400,
    noise: 1.0,
    how:
        'En la mañana, en ayunas y después de ir al baño, con poca ropa. '
        'Usa siempre la misma báscula.',
  ),
  chest(
    key: 'chestCm',
    label: 'Pecho',
    unit: 'cm',
    min: 50,
    max: 200,
    noise: 1.0,
    how:
        'A la altura de los pezones, con la cinta horizontal por debajo de '
        'las axilas. Mide al final de una exhalación normal.',
    guide: (Offset(0.329, 0.283), Offset(0.688, 0.283)),
  ),
  waist(
    key: 'waistCm',
    label: 'Cintura',
    unit: 'cm',
    min: 40,
    max: 200,
    noise: 1.0,
    how:
        'A la altura del ombligo, de pie y relajado, sin meter el abdomen. '
        'Mide al final de una exhalación normal.',
    guide: (Offset(0.363, 0.360), Offset(0.642, 0.360)),
  ),
  hip(
    key: 'hipCm',
    label: 'Cadera',
    unit: 'cm',
    min: 50,
    max: 200,
    noise: 1.0,
    how: 'En la parte más ancha de los glúteos, con los pies juntos.',
    guide: (Offset(0.329, 0.471), Offset(0.671, 0.471)),
  ),
  arm(
    key: 'armCm',
    label: 'Brazo contraído',
    unit: 'cm',
    min: 15,
    max: 70,
    noise: 0.5,
    how:
        'Brazo derecho doblado y el bíceps apretado, en la parte más ancha '
        'del brazo.',
    guide: (Offset(0.205, 0.300), Offset(0.318, 0.322)),
  ),
  thigh(
    key: 'thighCm',
    label: 'Muslo',
    unit: 'cm',
    min: 25,
    max: 100,
    noise: 1.0,
    how:
        'Pierna derecha, de pie con el peso repartido, justo debajo del '
        'pliegue del glúteo.',
    guide: (Offset(0.329, 0.599), Offset(0.475, 0.599)),
  ),
  calf(
    key: 'calfCm',
    label: 'Pantorrilla',
    unit: 'cm',
    min: 20,
    max: 70,
    noise: 0.5,
    how: 'Pierna derecha, de pie, en la parte más ancha de la pantorrilla.',
    guide: (Offset(0.288, 0.740), Offset(0.405, 0.740)),
  );

  const Measure({
    required this.key,
    required this.label,
    required this.unit,
    required this.min,
    required this.max,
    required this.noise,
    required this.how,
    this.guide,
  });

  /// Nombre del campo en el servidor.
  final String key;
  final String label;
  final String unit;
  final double min;
  final double max;
  final double noise;

  /// Cómo tomar la medida.
  final String how;

  /// Línea de la ilustración (fracciones del ancho y el alto de la imagen).
  final (Offset, Offset)? guide;

  /// Perímetros: todas menos el peso.
  static List<Measure> get girths => values.where((m) => m != weight).toList();
}

/// "71,5" — una cifra decimal solo cuando hace falta.
String formatNumber(double v) {
  final rounded = (v * 10).round() / 10;
  final text = rounded == rounded.roundToDouble()
      ? rounded.toStringAsFixed(0)
      : rounded.toStringAsFixed(1);
  return text.replaceAll('.', ',');
}

/// Lee "71,5" o "71.5".
double? parseNumber(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

class BodyMeasurement {
  const BodyMeasurement({
    required this.id,
    required this.day,
    required this.values,
    this.notes,
    this.byStaff = false,
  });

  final String id;

  /// Día de la medición (fecha local, sin hora).
  final DateTime day;
  final Map<Measure, double> values;
  final String? notes;

  /// La registró recepción o un administrador.
  final bool byStaff;

  factory BodyMeasurement.fromJson(Map<String, dynamic> json) {
    final day = (json['day'] as String).split('-').map(int.parse).toList();
    return BodyMeasurement(
      id: json['id'] as String,
      day: DateTime(day[0], day[1], day[2]),
      values: {
        for (final m in Measure.values)
          if (json[m.key] is num) m: (json[m.key] as num).toDouble(),
      },
      notes: json['notes'] as String?,
      byStaff: json['byStaff'] == true,
    );
  }
}

/// "2026-12-13"
String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

enum Trend { up, down, same }

/// Cambio de una medida entre dos registros.
class MeasureChange {
  const MeasureChange(this.measure, this.from, this.to);

  final Measure measure;
  final double from;
  final double to;

  double get delta => to - from;

  /// Dentro del margen de error se considera "sin cambio".
  Trend get trend => delta.abs() < measure.noise
      ? Trend.same
      : (delta > 0 ? Trend.up : Trend.down);

  /// "+1,5 cm", "−0,8 kg" o "Sin cambio"
  String get text {
    if (trend == Trend.same) return 'Sin cambio';
    final sign = delta > 0 ? '+' : '−';
    return '$sign${formatNumber(delta.abs())} ${measure.unit}';
  }
}

/// Cambio de [m] entre el registro más antiguo y el más reciente que la
/// tengan. [history] va del más reciente al más antiguo.
MeasureChange? changeOverall(List<BodyMeasurement> history, Measure m) {
  final withValue = history.where((h) => h.values.containsKey(m)).toList();
  if (withValue.length < 2) return null;
  return MeasureChange(
    m,
    withValue.last.values[m]!,
    withValue.first.values[m]!,
  );
}

/// Cambio de [m] respecto al registro anterior que la tenga.
MeasureChange? changeFromPrevious(List<BodyMeasurement> history, Measure m) {
  final withValue = history.where((h) => h.values.containsKey(m)).toList();
  if (withValue.length < 2) return null;
  return MeasureChange(m, withValue[1].values[m]!, withValue[0].values[m]!);
}

/// Lectura de peso y cintura juntos: si sube el peso sin que suba la cintura,
/// es más probable que sea músculo. Null si no hay datos suficientes o si no
/// hay nada claro que decir.
String? weightWaistReading(List<BodyMeasurement> history) {
  final w = changeOverall(history, Measure.weight);
  final c = changeOverall(history, Measure.waist);
  if (w == null || c == null) return null;
  return switch ((w.trend, c.trend)) {
    (Trend.up, Trend.same || Trend.down) =>
      'Subiste de peso sin aumentar la cintura: es más probable que estés '
          'ganando músculo.',
    (Trend.up, Trend.up) =>
      'Subieron el peso y la cintura: parte del aumento probablemente es '
          'grasa. Vale la pena revisar tu alimentación.',
    (Trend.down, Trend.down) =>
      'Bajaron el peso y la cintura: estás perdiendo grasa.',
    (Trend.same, Trend.down) =>
      'Tu peso se mantiene y la cintura bajó: buena señal de menos grasa y '
          'más músculo.',
    (Trend.down, Trend.same || Trend.up) =>
      'Bajaste de peso sin bajar la cintura: cuida comer suficiente proteína '
          'para no perder músculo.',
    _ => null,
  };
}
