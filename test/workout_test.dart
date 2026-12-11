import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/app.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/exercises/data/exercises_repository.dart';
import 'package:gym_app/features/routines/data/routines_repository.dart';
import 'package:gym_app/features/routines/domain/routine_models.dart';
import 'package:gym_app/features/workout/data/workouts_repository.dart';
import 'package:gym_app/features/workout/domain/workout_models.dart';
import 'package:gym_app/features/workout/presentation/workout_page.dart';

import 'app_flow_test.dart' show FakeAuthRepository;
import 'exercises_test.dart' show FakeExercisesRepository, press, squat;
import 'routines_test.dart' show FakeRoutinesRepository, clientWithProfile;

class FakeWorkoutsRepository extends WorkoutsRepository {
  FakeWorkoutsRepository() : super(Dio());

  WorkoutLog? previous;
  Map<String, dynamic>? saved;

  @override
  Future<WorkoutLog?> last(String routineId) async => previous;

  @override
  Future<WorkoutLog> save(Map<String, dynamic> body) async {
    saved = body;
    return const WorkoutLog(
      id: 'w1',
      durationMin: 30,
      completedSets: 0,
      totalSets: 0,
    );
  }
}

RoutineItem item(
  String id, {
  int sets = 3,
  int? durationSec,
  bool blocked = false,
  bool withExercise = true,
}) => RoutineItem(
  exerciseId: id,
  exercise: withExercise ? (id == squat.id ? squat : press) : null,
  prescription: ItemPrescription(
    sets: sets,
    repsMin: durationSec == null ? 8 : null,
    repsMax: durationSec == null ? 12 : null,
    durationSec: durationSec,
    restSec: 60,
    estimatedSec: 0,
    blocked: blocked,
  ),
);

RoutineDetail routineWith(List<RoutineItem> items) => RoutineDetail(
  id: 'r1',
  name: 'Pierna',
  items: items,
  warmupMin: 5,
  estimatedTotalMin: 30,
  availableMin: 60,
  fitsTime: true,
);

void main() {
  group('sesión de entrenamiento', () {
    test('precarga repeticiones y peso de la última vez', () {
      final last = EntryLog(
        exerciseId: squat.id,
        sets: const [
          SetLog(reps: 10, weightKg: 40, done: true),
          SetLog(reps: 9, weightKg: 42.5, done: true),
        ],
      );
      final d = ExerciseDraft.fromRoutine(item(squat.id), last);
      expect(d.sets.map((s) => s.reps), [10, 9, 12]);
      // La tercera serie no existía: repite el último peso conocido.
      expect(d.sets.map((s) => s.weightKg), [40, 42.5, 42.5]);

      final fresh = ExerciseDraft.fromRoutine(item(squat.id), null);
      expect(fresh.sets.map((s) => s.reps), [12, 12, 12]);
      expect(fresh.sets.every((s) => s.weightKg == null), isTrue);
    });

    test('ejercicios por tiempo usan la duración prescrita', () {
      final d = ExerciseDraft.fromRoutine(
        item(press.id, sets: 2, durationSec: 40),
        null,
      );
      expect(d.byTime, isTrue);
      expect(d.sets.map((s) => s.durationSec), [40, 40]);
      expect(d.sets.every((s) => s.reps == null), isTrue);
    });

    test('omite ejercicios bloqueados o retirados y arma el envío', () {
      final s = WorkoutSession.start(
        routineWith([
          item(squat.id, sets: 2),
          item(press.id, blocked: true),
          item('e9', withExercise: false),
        ]),
        null,
        DateTime.utc(2026, 12, 10, 18),
      );
      expect(s.exercises, hasLength(1));
      expect(s.totalSets, 2);
      s.exercises[0].sets[0]
        ..done = true
        ..weightKg = 50;
      expect(s.doneSets, 1);
      expect(
        s.toJson(
          finishedAt: DateTime.utc(2026, 12, 10, 18, 40),
          perceivedEffort: 8,
        ),
        {
          'routineId': 'r1',
          'startedAt': '2026-12-10T18:00:00.000Z',
          'finishedAt': '2026-12-10T18:40:00.000Z',
          'perceivedEffort': 8,
          'entries': [
            {
              'exerciseId': squat.id,
              'sets': [
                {'reps': 12, 'weightKg': 50.0, 'done': true},
                {'reps': 12, 'done': false},
              ],
            },
          ],
        },
      );
    });
  });

  testWidgets('entrena una rutina: series, descanso y guardado', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final routines = FakeRoutinesRepository();
    routines.saved['r1'] = routineWith([
      item(squat.id, sets: 2),
      item(press.id, sets: 1, durationSec: 3),
    ]);
    final workouts = FakeWorkoutsRepository()
      ..previous = WorkoutLog(
        id: 'w0',
        durationMin: 30,
        completedSets: 2,
        totalSets: 2,
        entries: [
          EntryLog(
            exerciseId: squat.id,
            sets: const [SetLog(reps: 10, weightKg: 40, done: true)],
          ),
        ],
      );
    var now = DateTime(2026, 12, 10, 18);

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
          workoutsRepositoryProvider.overrideWithValue(workouts),
          workoutClockProvider.overrideWithValue(() => now),
        ],
        child: const GymApp(),
      ),
    );
    await tester.pumpAndSettle();

    // El reloj de la sesión no deja que la pantalla "se quede quieta":
    // se avanza el tiempo a mano.
    Future<void> step([int ms = 400]) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(Duration(milliseconds: ms));
      }
    }

    Future<void> tick(int seconds) async {
      for (var i = 0; i < seconds; i++) {
        now = now.add(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }
    }

    await tester.tap(find.text('Mis rutinas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pierna'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('routine.start')));
    await step();

    expect(find.text('CUÁDRICEPS · 1 DE 2'), findsOneWidget);
    expect(find.text(squat.name), findsOneWidget);
    // Precargado de la última vez: 10 reps y 40 kg en la serie 1.
    expect(
      find.descendant(
        of: find.byKey(const Key('workout.reps.1')),
        matching: find.text('10'),
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, '40'), findsWidgets);

    // Marca la serie 1: arranca el descanso de 60 s.
    await tester.tap(find.byKey(const Key('workout.done.1')));
    await step(100);
    expect(find.byKey(const Key('workout.rest')), findsOneWidget);
    int restLeft() {
      final texts = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byKey(const Key('workout.rest')),
              matching: find.byType(Text),
            ),
          )
          .map((t) => t.data ?? '');
      final mmss = texts.firstWhere((t) => RegExp(r'^\d\d:\d\d$').hasMatch(t));
      final [m, sec] = mmss.split(':').map(int.parse).toList();
      return m * 60 + sec;
    }

    final before = restLeft();
    expect(before, inInclusiveRange(59, 60));
    await tick(2);
    expect(restLeft(), before - 2);
    await tester.tap(find.text('Saltar'));
    await step(100);
    expect(find.byKey(const Key('workout.rest')), findsNothing);

    // Una repetición más en la serie 2 y la marca.
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('workout.reps.2')),
        matching: find.byIcon(Icons.add),
      ),
    );
    await tester.tap(find.byKey(const Key('workout.done.2')));
    await step(100);
    await tester.tap(find.text('Saltar'));
    await step(100);
    await tester.tap(find.text('Siguiente ejercicio'));
    await step();

    // Ejercicio por tiempo: cuenta regresiva y se marca solo.
    expect(find.text('CUÁDRICEPS · 2 DE 2'), findsOneWidget);
    await tester.tap(find.text('Iniciar'));
    await step(100);
    expect(find.byKey(const Key('workout.hold.1')), findsOneWidget);
    await tick(3);
    expect(find.byKey(const Key('workout.hold.1')), findsNothing);
    // Es la última serie de la rutina: no hay descanso.
    expect(find.byKey(const Key('workout.rest')), findsNothing);

    await tester.tap(find.text('Terminar'));
    await step();
    expect(find.text('3/3'), findsOneWidget);
    await tester.tap(find.text('Guardar entrenamiento'));
    await step();
    expect(find.text('¡Buen trabajo!'), findsOneWidget);
    expect(workouts.saved, {
      'routineId': 'r1',
      'startedAt': isA<String>(),
      'finishedAt': isA<String>(),
      'perceivedEffort': 6,
      'entries': [
        {
          'exerciseId': squat.id,
          'sets': [
            {'reps': 10, 'weightKg': 40.0, 'done': true},
            {'reps': 13, 'weightKg': 40.0, 'done': true},
          ],
        },
        {
          'exerciseId': press.id,
          'sets': [
            {'durationSec': 3, 'done': true},
          ],
        },
      ],
    });
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.text('Entrenamiento guardado'), findsOneWidget);
  });
}
