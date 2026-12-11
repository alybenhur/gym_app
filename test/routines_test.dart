import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/app.dart';
import 'package:gym_app/core/network/api_exception.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/auth/domain/app_user.dart';
import 'package:gym_app/features/exercises/domain/exercise_models.dart';
import 'package:gym_app/features/exercises/data/exercises_repository.dart';
import 'package:gym_app/features/profile/domain/physical_profile.dart';
import 'package:gym_app/features/routines/data/routines_repository.dart';
import 'package:gym_app/features/routines/domain/routine_models.dart';

import 'app_flow_test.dart' show FakeAuthRepository;
import 'exercises_test.dart' show FakeExercisesRepository, press, squat;

final clientWithProfile = AppUser(
  id: 'c1',
  email: 'ana@correo.com',
  role: UserRole.client,
  firstName: 'Ana',
  lastName: 'Pérez',
  profile: PhysicalProfile(
    birthDate: DateTime(1995, 6, 15),
    sex: Sex.female,
    weightKg: 62,
    heightCm: 165,
    level: TrainingLevel.intermediate,
    goal: TrainingGoal.hypertrophy,
    daysPerWeek: 3,
    minutesPerSession: 60,
  ),
);

/// Motor falso: 3 series de 8–12 y 60 s de descanso, salvo ajuste del cliente.
class FakeRoutinesRepository extends RoutinesRepository {
  FakeRoutinesRepository() : super(Dio());

  final saved = <String, RoutineDetail>{};
  final previews = <List<Map<String, dynamic>>>[];
  Map<String, Object?>? created;
  ApiException? listError;
  bool outdated = false;

  RoutinePlan _plan(List<DraftItem> items) => RoutinePlan(
    exercises: [
      for (final i in items)
        ItemPrescription(
          sets: i.override.sets ?? 3,
          repsMin: i.override.repsMin ?? 8,
          repsMax: i.override.repsMax ?? 12,
          restSec: i.override.restSec ?? 60,
          tempo: const [3, 0, 1],
          estimatedSec: 240,
          customized: !i.override.isEmpty,
        ),
    ],
    warmupMin: 5,
    estimatedTotalMin: 5 + 4 * items.length,
    availableMin: 60,
    fitsTime: true,
  );

  @override
  Future<List<RoutineSummary>> list() async {
    if (listError != null) throw listError!;
    return [
      for (final r in saved.values)
        RoutineSummary(
          id: r.id,
          name: r.name,
          daysOfWeek: r.daysOfWeek,
          exerciseCount: r.items.length,
          estimatedTotalMin: r.estimatedTotalMin,
          muscleGroups: [
            ...{for (final i in r.items) ?i.exercise?.group},
          ],
        ),
    ];
  }

  @override
  Future<RoutinePlan> preview(List<DraftItem> items) async {
    previews.add([for (final i in items) i.toJson()]);
    return _plan(items);
  }

  @override
  Future<RoutineDetail> create({
    required String name,
    required List<int> daysOfWeek,
    String? notes,
    required List<DraftItem> items,
  }) async {
    created = {
      'name': name,
      'days': daysOfWeek,
      'items': [for (final i in items) i.toJson()],
    };
    final plan = _plan(items);
    final detail = RoutineDetail(
      id: 'r${saved.length + 1}',
      name: name,
      daysOfWeek: daysOfWeek,
      items: [
        for (final (n, i) in items.indexed)
          RoutineItem(
            exerciseId: i.exercise.id,
            exercise: i.exercise,
            override: i.override,
            prescription: plan.exercises[n],
          ),
      ],
      warmupMin: plan.warmupMin,
      estimatedTotalMin: plan.estimatedTotalMin,
      availableMin: plan.availableMin,
      fitsTime: true,
      outdated: outdated,
    );
    saved[detail.id] = detail;
    return detail;
  }

  @override
  Future<RoutineDetail> get(String id) async => saved[id]!;

  @override
  Future<RoutineDetail> recalculate(String id) async {
    final r = saved[id]!;
    return saved[id] = RoutineDetail(
      id: r.id,
      name: r.name,
      daysOfWeek: r.daysOfWeek,
      items: r.items,
      warmupMin: r.warmupMin,
      estimatedTotalMin: r.estimatedTotalMin,
      availableMin: r.availableMin,
      fitsTime: r.fitsTime,
    );
  }

  @override
  Future<void> delete(String id) async => saved.remove(id);
}

void main() {
  late FakeRoutinesRepository routines;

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
          routinesRepositoryProvider.overrideWithValue(routines),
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

  setUp(() => routines = FakeRoutinesRepository());

  testWidgets('el cliente arma una rutina con cálculo en vivo y ajuste', (
    tester,
  ) async {
    await startApp(tester);
    await tap(tester, find.text('Mis rutinas'));
    expect(find.text('Arma tu primera rutina'), findsOneWidget);
    await tap(tester, find.text('Crear rutina'));

    // El nombre está marcado como obligatorio.
    expect(find.text('Obligatorio'), findsOneWidget);
    // Guardar no se activa sin ejercicios.
    final save = find.widgetWithText(FilledButton, 'Guardar rutina');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('routine.name')), 'Pierna');
    await tap(tester, find.byKey(const Key('routine.day.1')));
    await tap(tester, find.byKey(const Key('routine.add')));

    // Selector: filtrar por categoría cambia la lista y la categoría marcada.
    expect(find.text('Agregar ejercicios'), findsWidgets);
    await tap(tester, find.widgetWithText(ChoiceChip, 'Pecho'));
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Pecho'))
          .selected,
      isTrue,
    );
    // Elige dos ejercicios.
    await tap(tester, find.text(squat.name));
    await tap(tester, find.text(press.name));
    await tap(tester, find.text('Agregar 2 ejercicios'));

    // Cálculo en vivo (tras la pausa de 350 ms).
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('1. ${squat.name}'), findsOneWidget);
    expect(find.text('2. ${press.name}'), findsOneWidget);
    // Los dos son de cuádriceps: una sola sección con su encabezado.
    expect(find.byKey(const Key('section.QUADRICEPS')), findsOneWidget);
    expect(find.text('2 ejercicios'), findsOneWidget);
    expect(find.text('3 × 8–12'), findsNWidgets(2));
    expect(find.text('≈ 13 min de 60 disponibles'), findsOneWidget);

    // Ajusta las series del segundo ejercicio.
    await tap(tester, find.text('2. ${press.name}'));
    expect(
      find.text('Calculado para ti: 3 × 8–12 · descanso 60 s'),
      findsOneWidget,
    );
    await tap(tester, find.byTooltip('Más').first);
    await tap(tester, find.text('Aplicar'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(routines.previews.last[1], {
      'exerciseId': press.id,
      'override': {
        'sets': 4,
        'repsRange': [8, 12],
        'restSec': 60,
      },
    });
    expect(find.text('4 × 8–12'), findsOneWidget);
    expect(find.text('Ajustado'), findsOneWidget);

    // Sin nombre: el botón responde y avisa en el campo, sin guardar.
    await tester.enterText(find.byKey(const Key('routine.name')), '');
    await tester.pump();
    await tap(tester, save);
    expect(routines.created, isNull);
    expect(find.text('El nombre es obligatorio'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('routine.name')), 'Pierna');
    // El aviso se desvanece con una animación corta.
    await tester.pumpAndSettle();
    expect(find.text('El nombre es obligatorio'), findsNothing);

    await tap(tester, save);
    expect(routines.created, {
      'name': 'Pierna',
      'days': [1],
      'items': [
        {'exerciseId': squat.id},
        routines.previews.last[1],
      ],
    });
    // Queda en el detalle de la rutina nueva.
    expect(find.text('Pierna'), findsOneWidget);
    expect(find.text('CALENTAMIENTO: 5 MIN'), findsOneWidget);
    expect(find.text('Lun'), findsOneWidget);
  });

  testWidgets('detalle: recalcular si quedó desactualizada y borrar', (
    tester,
  ) async {
    routines.outdated = true;
    await routines.create(
      name: 'Torso',
      daysOfWeek: [2, 4],
      items: [const DraftItem(squat)],
    );
    await startApp(tester);
    await tap(tester, find.text('Mis rutinas'));
    expect(find.text('Torso'), findsOneWidget);
    expect(find.text('Cuádriceps'), findsOneWidget);
    expect(find.text('1 ejercicio · ≈ 9 min'), findsOneWidget);

    await tap(tester, find.text('Torso'));
    expect(find.textContaining('Tu perfil o las reglas'), findsOneWidget);
    await tap(tester, find.text('Recalcular'));
    expect(find.textContaining('Tu perfil o las reglas'), findsNothing);

    await tap(tester, find.byTooltip('Borrar'));
    await tap(tester, find.widgetWithText(FilledButton, 'Borrar'));
    expect(routines.saved, isEmpty);
    expect(find.text('Arma tu primera rutina'), findsOneWidget);
  });

  testWidgets('sin membresía vigente lleva a renovarla', (tester) async {
    routines.listError = const ApiException(
      'MEMBERSHIP_EXPIRED',
      'Tu membresía no está vigente. Renueva tu plan para usar las rutinas',
      statusCode: 403,
    );
    await startApp(tester);
    await tap(tester, find.text('Mis rutinas'));
    expect(find.textContaining('Tu membresía no está vigente'), findsOneWidget);
    expect(find.text('Ver mi membresía'), findsOneWidget);
  });

  test('agrupa por grupo muscular en el orden en que aparecen', () {
    const chest = ExerciseSummary(
      id: 'c',
      name: 'Press',
      group: MuscleGroup.chest,
      difficulty: Difficulty.beginner,
    );
    const back = ExerciseSummary(
      id: 'b',
      name: 'Remo',
      group: MuscleGroup.back,
      difficulty: Difficulty.beginner,
    );
    const fly = ExerciseSummary(
      id: 'f',
      name: 'Aperturas',
      group: MuscleGroup.chest,
      difficulty: Difficulty.beginner,
    );
    final items = [chest, back, squat, fly, press];
    expect(groupedByMuscle(items, (e) => e.group).map((e) => e.id), [
      'c',
      'f',
      'b',
      squat.id,
      press.id,
    ]);
    final sections = muscleSections(items, (e) => e.group);
    expect(sections.map((s) => s.label), ['Pecho', 'Espalda', 'Cuádriceps']);
    expect(sections.map((s) => s.items.length), [2, 1, 2]);
    // Sin grupo (ejercicio retirado), al final.
    expect(
      muscleSections<ExerciseSummary?>([
        null,
        chest,
      ], (e) => e?.group).map((s) => s.label),
      ['Pecho', 'Otros'],
    );
  });

  test('textos de la prescripción', () {
    const reps = ItemPrescription(
      sets: 4,
      repsMin: 8,
      repsMax: 12,
      restSec: 90,
      tempo: [3, 0, 1],
      estimatedSec: 0,
    );
    expect(reps.volumeText, '4 × 8–12');
    expect(reps.restText, 'Descanso 90 s');
    expect(reps.tempoText, 'Ritmo 3-0-1');
    const plank = ItemPrescription(
      sets: 3,
      durationSec: 40,
      restSec: 60,
      estimatedSec: 0,
    );
    expect(plank.volumeText, '3 × 40 s');
    expect(plank.tempoText, isNull);
    const bike = ItemPrescription(
      sets: 1,
      durationSec: 900,
      restSec: 0,
      estimatedSec: 0,
    );
    expect(bike.volumeText, '1 × 15 min');
    expect(bike.restText, 'Sin descanso');
    expect(daysText([1, 4]), 'Lun, Jue');
    expect(daysText([]), 'Sin días fijos');
  });
}
