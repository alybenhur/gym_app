import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/app.dart';
import 'package:gym_app/core/network/api_exception.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/cycles/data/cycles_repository.dart';
import 'package:gym_app/features/exercises/data/exercises_repository.dart';
import 'package:gym_app/features/exercises/domain/exercise_models.dart';
import 'package:gym_app/features/routines/data/routines_repository.dart';
import 'package:gym_app/features/routines/domain/routine_models.dart';

import 'app_flow_test.dart' show FakeAuthRepository;
import 'cycles_test.dart' show FakeCyclesRepository;
import 'exercises_test.dart' show FakeExercisesRepository, press, squat;
import 'routines_test.dart' show FakeRoutinesRepository, clientWithProfile;

const _templates = [
  RoutineTemplate(
    slug: 'cuerpo-completo-3-dias',
    name: 'Cuerpo completo, 3 días',
    daysPerWeek: 3,
    description: 'Tres sesiones de cuerpo completo.',
    days: [
      TemplateDay(name: 'Cuerpo completo A', daysOfWeek: [1], focus: 'A'),
      TemplateDay(name: 'Cuerpo completo B', daysOfWeek: [3], focus: 'B'),
    ],
    recommended: true,
  ),
  RoutineTemplate(
    slug: 'torso-pierna-4-dias',
    name: 'Torso y pierna, 4 días',
    daysPerWeek: 4,
    description: 'Dos de torso y dos de pierna.',
  ),
];

ItemPrescription _p(int sets) => ItemPrescription(
  sets: sets,
  repsMin: 8,
  repsMax: 12,
  restSec: 90,
  estimatedSec: 400,
);

TemplatePreview _preview() => TemplatePreview(
  template: _templates[0],
  routines: [
    TemplateRoutine(
      name: 'Cuerpo completo A',
      daysOfWeek: const [1],
      focus: 'Sentadilla y pecho',
      exercises: [squat, press],
      plan: RoutinePlan(
        exercises: [_p(4), _p(3)],
        warmupMin: 5,
        estimatedTotalMin: 47,
        availableMin: 60,
        fitsTime: true,
      ),
      skipped: const ['Se omitió Prensa de piernas por tus lesiones'],
    ),
    TemplateRoutine(
      name: 'Cuerpo completo B',
      daysOfWeek: const [3],
      focus: 'Espalda',
      exercises: [press],
      plan: RoutinePlan(
        exercises: [_p(3)],
        warmupMin: 5,
        estimatedTotalMin: 30,
        availableMin: 60,
        fitsTime: true,
      ),
    ),
  ],
  weeklyVolume: const [
    WeeklyVolume(group: MuscleGroup.chest, sets: 8, status: VolumeStatus.low),
    WeeklyVolume(
      group: MuscleGroup.quadriceps,
      sets: 14.5,
      status: VolumeStatus.ok,
    ),
    WeeklyVolume(group: MuscleGroup.core, sets: 6, status: VolumeStatus.na),
  ],
  volumeMin: 10,
  volumeMax: 20,
);

class FakeTemplatesRepository extends FakeRoutinesRepository {
  final applied = <String>[];
  ApiException? applyError;

  @override
  Future<List<RoutineTemplate>> templates() async => _templates;

  @override
  Future<TemplatePreview> templatePreview(String slug) async => _preview();

  @override
  Future<List<String>> applyTemplate(String slug) async {
    if (applyError != null) throw applyError!;
    applied.add(slug);
    return ['t1', 't2', 't3'];
  }
}

void main() {
  late FakeTemplatesRepository repo;
  late FakeCyclesRepository cycles;

  Future<void> startApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository()..saved = clientWithProfile,
          ),
          routinesRepositoryProvider.overrideWithValue(repo),
          cyclesRepositoryProvider.overrideWithValue(cycles),
          exercisesRepositoryProvider.overrideWithValue(
            FakeExercisesRepository(),
          ),
        ],
        child: const GymApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  setUp(() {
    repo = FakeTemplatesRepository();
    cycles = FakeCyclesRepository();
  });

  test('setsText usa coma decimal y singular', () {
    expect(setsText(1), '1 serie');
    expect(setsText(12), '12 series');
    expect(setsText(7.5), '7,5 series');
  });

  test('lee la vista previa de la API', () {
    final p = TemplatePreview.fromJson({
      'slug': 'x',
      'name': 'X',
      'daysPerWeek': 2,
      'description': 'd',
      'recommended': true,
      'days': [],
      'routines': [],
      'weeklyVolume': [
        {'group': 'BACK', 'sets': 24, 'status': 'OK'},
        {'group': 'CALVES', 'sets': 6, 'status': 'NA'},
        {'group': 'CHEST', 'sets': 8, 'status': 'LOW'},
      ],
      'volumeRange': [6, 12],
    });
    expect(p.template.recommended, isTrue);
    expect(p.volumeMin, 6);
    expect(p.volumeMax, 12);
    expect(p.weeklyVolume.map((v) => v.status), [
      VolumeStatus.ok,
      VolumeStatus.na,
      VolumeStatus.low,
    ]);
  });

  testWidgets('elige la plantilla recomendada y la agrega a Mis rutinas', (
    tester,
  ) async {
    await startApp(tester);
    await tap(tester, find.text('Mis rutinas'));
    await tap(tester, find.byKey(const Key('routines.templates')));

    expect(find.text('Basadas en la evidencia'), findsOneWidget);
    expect(find.text('Recomendada para ti'), findsOneWidget);
    expect(find.text('Torso y pierna, 4 días'), findsOneWidget);

    await tap(tester, find.byKey(const Key('template.cuerpo-completo-3-dias')));
    // Volumen semanal: grupos valorados con barra; los demás, en una línea.
    expect(find.text('Series por semana'), findsOneWidget);
    expect(find.text('8 series · Bajo'), findsOneWidget);
    expect(find.text('14,5 series'), findsOneWidget);
    expect(find.textContaining('Abdomen y core 6 series'), findsOneWidget);
    // Cada día con sus ejercicios y prescripción.
    expect(find.byKey(const Key('template.day.Cuerpo completo A')), findsOne);
    expect(find.text('4 × 8–12'), findsOneWidget);
    expect(
      find.text('Se omitió Prensa de piernas por tus lesiones'),
      findsOneWidget,
    );

    await tap(tester, find.byKey(const Key('template.apply')));
    expect(find.text('¿Usar esta plantilla?'), findsOneWidget);
    await tap(tester, find.byKey(const Key('template.confirm')));
    expect(repo.applied, ['cuerpo-completo-3-dias']);
    // Por defecto también empieza un ciclo de 8 semanas con esas rutinas.
    expect(cycles.created.single, {
      'name': 'Cuerpo completo, 3 días',
      'routineIds': ['t1', 't2', 't3'],
      'weeks': 8,
    });
    expect(
      find.text('Se agregaron 3 rutinas y empezó tu ciclo de 8 semanas'),
      findsOneWidget,
    );
    // Vuelve a Mis rutinas con la flecha para regresar al inicio.
    expect(find.text('Rutinas recomendadas'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('muestra el error si se pasa del límite de rutinas', (
    tester,
  ) async {
    repo.applyError = const ApiException(
      'ROUTINE_LIMIT',
      'Esta plantilla agrega 3 rutinas y puedes tener hasta 10',
    );
    await startApp(tester);
    await tap(tester, find.text('Mis rutinas'));
    await tap(tester, find.byKey(const Key('routines.templates')));
    await tap(tester, find.byKey(const Key('template.cuerpo-completo-3-dias')));
    await tap(tester, find.byKey(const Key('template.apply')));
    await tap(tester, find.byKey(const Key('template.confirm')));
    expect(repo.applied, isEmpty);
    expect(find.textContaining('puedes tener hasta 10'), findsOneWidget);
    // Sigue en la plantilla y puede volver a intentarlo.
    expect(find.text('Series por semana'), findsOneWidget);
  });
}
