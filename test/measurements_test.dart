import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/app.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/measurements/data/measurements_repository.dart';
import 'package:gym_app/features/measurements/domain/measurement_models.dart';
import 'package:gym_app/features/workout/data/workouts_repository.dart';
import 'package:gym_app/features/workout/domain/workout_models.dart';

import 'app_flow_test.dart' show FakeAuthRepository;
import 'progress_test.dart' show FakeProgressRepository;
import 'routines_test.dart' show clientWithProfile;

BodyMeasurement measurement(
  String id,
  DateTime day,
  Map<Measure, double> values, {
  bool byStaff = false,
}) => BodyMeasurement(id: id, day: day, values: values, byStaff: byStaff);

class FakeMeasurementsRepository extends MeasurementsRepository {
  FakeMeasurementsRepository() : super(Dio());

  /// Del más reciente al más antiguo, como el servidor.
  List<BodyMeasurement> rows = [];
  final saved = <Map<Measure, double>>[];
  final deleted = <String>[];

  @override
  Future<List<BodyMeasurement>> list({
    String? clientId,
    int limit = 60,
  }) async => List.of(rows);

  @override
  Future<BodyMeasurement> save({
    required DateTime day,
    required Map<Measure, double> values,
    String? notes,
    String? clientId,
  }) async {
    saved.add(values);
    final m = measurement('m${saved.length}', day, values);
    rows = [m, ...rows.where((r) => r.day != day)];
    return m;
  }

  @override
  Future<void> delete(String id) async {
    deleted.add(id);
    rows = rows.where((r) => r.id != id).toList();
  }
}

class FakeStrengthRepository extends FakeProgressRepository {
  StrengthReport report = const StrengthReport(maxReps: 10, exercises: []);

  @override
  Future<StrengthReport> strength({int weeks = 12}) async => report;
}

void main() {
  group('cambios y lecturas', () {
    final old = DateTime(2026, 10, 1);
    final mid = DateTime(2026, 11, 1);
    final now = DateTime(2026, 12, 1);

    test('los cambios dentro del margen cuentan como "sin cambio"', () {
      final history = [
        measurement('3', now, {Measure.weight: 72, Measure.arm: 32}),
        measurement('2', mid, {Measure.weight: 71.4}),
        measurement('1', old, {Measure.weight: 70, Measure.arm: 31.7}),
      ];
      final previous = changeFromPrevious(history, Measure.weight)!;
      expect(previous.trend, Trend.same);
      expect(previous.text, 'Sin cambio');
      final overall = changeOverall(history, Measure.weight)!;
      expect(overall.trend, Trend.up);
      expect(overall.text, '+2 kg');
      // 0,3 cm en el brazo está dentro del margen de 0,5 cm.
      expect(changeOverall(history, Measure.arm)!.trend, Trend.same);
      expect(changeOverall(history, Measure.calf), isNull);
    });

    test('peso y cintura juntos', () {
      List<BodyMeasurement> h(double w0, double c0, double w1, double c1) => [
        measurement('2', now, {Measure.weight: w1, Measure.waist: c1}),
        measurement('1', old, {Measure.weight: w0, Measure.waist: c0}),
      ];
      expect(weightWaistReading(h(70, 80, 72, 80.5)), contains('músculo'));
      expect(weightWaistReading(h(70, 80, 72, 82)), contains('grasa'));
      expect(
        weightWaistReading(h(72, 84, 70, 82)),
        contains('perdiendo grasa'),
      );
      expect(
        weightWaistReading(h(70, 82, 70.3, 80)),
        contains('menos grasa y más músculo'),
      );
      expect(weightWaistReading(h(70, 80, 70.2, 80.4)), isNull);
      expect(weightWaistReading(h(70, 80, 70, 80).sublist(0, 1)), isNull);
    });

    test('números con coma y sin decimales de más', () {
      expect(formatNumber(71.5), '71,5');
      expect(formatNumber(72), '72');
      expect(parseNumber('71,5'), 71.5);
      expect(parseNumber('abc'), isNull);
    });
  });

  group('pantallas', () {
    late FakeMeasurementsRepository measurements;
    late FakeStrengthRepository workouts;

    Future<void> openTab(WidgetTester tester, String tab) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              FakeAuthRepository()..saved = clientWithProfile,
            ),
            workoutsRepositoryProvider.overrideWithValue(workouts),
            measurementsRepositoryProvider.overrideWithValue(measurements),
          ],
          child: const GymApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mi progreso'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
    }

    /// Escribe en un campo del formulario, desplazándolo a la vista.
    Future<void> typeIn(WidgetTester tester, String key, String text) async {
      final field = find.byKey(Key(key));
      await tester.scrollUntilVisible(
        field,
        120,
        scrollable: find
            .ancestor(
              of: find.byKey(const Key('measure.weight')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.enterText(field, text);
    }

    setUp(() {
      measurements = FakeMeasurementsRepository();
      workouts = FakeStrengthRepository();
    });

    testWidgets('registra las primeras medidas con la guía', (tester) async {
      await openTab(tester, 'Medidas');
      expect(find.text('Lleva el control de tu cuerpo'), findsOneWidget);
      await tester.tap(find.byKey(const Key('measurements.add')));
      await tester.pumpAndSettle();

      final title = find.byKey(const Key('measure.guideTitle'));
      expect(tester.widget<Text>(title).data, 'Peso');
      await tester.enterText(find.byKey(const Key('measure.weight')), '71,5');
      await tester.tap(find.byKey(const Key('measure.waist')));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(title).data, 'Cintura');
      expect(find.textContaining('altura del ombligo'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('measure.waist')), '82');
      await typeIn(tester, 'measure.arm', '120');

      await tester.tap(find.byKey(const Key('measure.save')));
      await tester.pumpAndSettle();
      expect(find.text('Entre 15 y 70 cm'), findsOneWidget);
      expect(measurements.saved, isEmpty);

      await typeIn(tester, 'measure.arm', '31,5');
      await tester.tap(find.byKey(const Key('measure.save')));
      await tester.pumpAndSettle();
      expect(measurements.saved.single, {
        Measure.weight: 71.5,
        Measure.waist: 82,
        Measure.arm: 31.5,
      });

      // De vuelta en la pestaña, con la última medición.
      expect(find.textContaining('Última medición'), findsOneWidget);
      expect(find.text('71,5 kg'), findsOneWidget);
      expect(find.text('31,5 cm'), findsOneWidget);
    });

    testWidgets('sin medidas no deja guardar', (tester) async {
      await openTab(tester, 'Medidas');
      await tester.tap(find.byKey(const Key('measurements.add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('measure.save')));
      await tester.pumpAndSettle();
      expect(find.text('Escribe al menos una medida'), findsOneWidget);
      expect(measurements.saved, isEmpty);
    });

    testWidgets('cambios, lectura, evolución y borrar', (tester) async {
      final today = DateTime.now();
      final day = DateTime(today.year, today.month, today.day);
      measurements.rows = [
        measurement('m2', day.subtract(const Duration(days: 3)), {
          Measure.weight: 72,
          Measure.waist: 80,
        }, byStaff: true),
        measurement('m1', day.subtract(const Duration(days: 40)), {
          Measure.weight: 70,
          Measure.waist: 80.5,
        }),
      ];
      await openTab(tester, 'Medidas');

      expect(find.textContaining('(hace 3 días)'), findsOneWidget);
      expect(find.text('+2 kg'), findsWidgets);
      expect(find.text('Sin cambio'), findsOneWidget);
      expect(find.byKey(const Key('measurements.reading')), findsOneWidget);
      expect(find.textContaining('ganando músculo'), findsOneWidget);
      expect(find.text('Evolución'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Cintura'));
      await tester.pumpAndSettle();
      expect(find.textContaining(': Sin cambio'), findsOneWidget);

      final list = find
          .ancestor(
            of: find.text('Evolución'),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.textContaining('Registrada en recepción'),
        300,
        scrollable: list,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('measurement.delete.m1')),
        300,
        scrollable: list,
      );
      await tester.tap(find.byKey(const Key('measurement.delete.m1')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Borrar'));
      await tester.pumpAndSettle();
      expect(measurements.deleted, ['m1']);
      expect(find.byKey(const Key('measurements.reading')), findsNothing);
    });

    testWidgets('fuerza estimada por ejercicio', (tester) async {
      workouts.report = StrengthReport(
        maxReps: 10,
        exercises: [
          ExerciseStrength(
            exerciseId: 'e1',
            name: 'Press de banca',
            sessions: 5,
            changePct: 12.1,
            points: [
              StrengthPoint(
                week: DateTime(2026, 11, 23),
                e1rmKg: 53.5,
                weightKg: 40,
                reps: 10,
              ),
              StrengthPoint(
                week: DateTime(2026, 12, 7),
                e1rmKg: 60,
                weightKg: 50,
                reps: 6,
              ),
            ],
          ),
          ExerciseStrength(
            exerciseId: 'e2',
            name: 'Sentadilla',
            sessions: 1,
            points: [
              StrengthPoint(
                week: DateTime(2026, 12, 7),
                e1rmKg: 80,
                weightKg: 70,
                reps: 4,
              ),
            ],
          ),
        ],
      );
      await openTab(tester, 'Fuerza');
      expect(find.text('Fuerza estimada (1RM)'), findsOneWidget);
      expect(find.text('≈ 60 kg · mejor serie 6 × 50 kg'), findsOneWidget);
      expect(find.text('+12,1 %'), findsOneWidget);
      expect(find.text('Pocos datos'), findsOneWidget);
      expect(find.textContaining('5 sesiones'), findsOneWidget);
    });

    testWidgets('fuerza sin datos explica cómo obtenerlos', (tester) async {
      await openTab(tester, 'Fuerza');
      expect(find.text('Aún no hay datos de fuerza'), findsOneWidget);
    });
  });
}
