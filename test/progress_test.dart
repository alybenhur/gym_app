import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/app.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/workout/data/workouts_repository.dart';
import 'package:gym_app/features/workout/domain/workout_models.dart';
import 'package:gym_app/features/workout/presentation/progress_page.dart';

import 'app_flow_test.dart' show FakeAuthRepository;
import 'routines_test.dart' show clientWithProfile;
import 'workout_test.dart' show FakeWorkoutsRepository;

WorkoutLog session(int i, {DateTime? at}) => WorkoutLog(
  id: 'w$i',
  routineName: i.isEven ? 'Torso' : null,
  finishedAt: at ?? DateTime(2026, 12, 10, 18).subtract(Duration(days: i)),
  durationMin: 45,
  perceivedEffort: 7,
  completedSets: 10,
  totalSets: 12,
  entries: const [
    EntryLog(
      exerciseId: 'e1',
      exerciseName: 'Press de banca',
      sets: [
        SetLog(reps: 10, weightKg: 40, done: true),
        SetLog(reps: 8, weightKg: 42.5, done: false),
      ],
    ),
    EntryLog(
      exerciseId: 'e2',
      exerciseName: 'Plancha',
      sets: [SetLog(durationSec: 40, done: true)],
    ),
  ],
);

class FakeProgressRepository extends FakeWorkoutsRepository {
  List<WorkoutLog> all = [];
  final befores = <DateTime?>[];
  WorkoutStats statsValue = WorkoutStats(
    weeks: [
      for (var i = 0; i < 8; i++)
        WeekStat(
          start: DateTime(2026, 10, 19).add(Duration(days: 7 * i)),
          sessions: i % 4,
          minutes: 45 * (i % 4),
        ),
    ],
    weekSessions: 2,
    weekGoal: 3,
    monthSessions: 6,
    monthMinutes: 275,
    monthSets: 64,
    totalSessions: 21,
    totalMinutes: 950,
  );

  @override
  Future<WorkoutStats> stats({int weeks = 8}) async => statsValue;

  @override
  Future<List<WorkoutLog>> history({
    String? routineId,
    int limit = 20,
    DateTime? before,
  }) async {
    befores.add(before);
    final rows = before == null
        ? all
        : all.where((w) => w.finishedAt!.isBefore(before)).toList();
    return rows.take(limit).toList();
  }
}

void main() {
  late FakeProgressRepository repo;

  Future<void> openProgress(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository()..saved = clientWithProfile,
          ),
          workoutsRepositoryProvider.overrideWithValue(repo),
        ],
        child: const GymApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mi progreso'));
    await tester.pumpAndSettle();
  }

  setUp(() => repo = FakeProgressRepository());

  testWidgets('resumen de la semana, del mes y gráfica', (tester) async {
    repo.all = [session(0), session(1)];
    await openProgress(tester);

    expect(find.byKey(const Key('progress.week')), findsOneWidget);
    expect(find.text('2/3'), findsOneWidget);
    expect(find.text('Te falta 1 de 3 días'), findsOneWidget);
    expect(find.text('6'), findsWidgets);
    expect(find.text('4 h 35 min'), findsOneWidget);
    expect(find.text('64'), findsOneWidget);
    expect(find.text('Últimas 8 semanas'), findsOneWidget);
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('Meta'), findsOneWidget);
    expect(
      find.text('En total: 21 entrenamientos · 15 h 50 min'),
      findsOneWidget,
    );
  });

  testWidgets('historial con detalle de la sesión', (tester) async {
    repo.all = [session(0), session(1)];
    await openProgress(tester);

    expect(find.text('Torso'), findsOneWidget);
    expect(find.text('Entrenamiento libre'), findsOneWidget);
    expect(
      find.text('Jue 10 dic · 18:00 · 45 min · 10/12 series'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Torso'));
    await tester.tap(find.text('Torso'));
    await tester.pumpAndSettle();
    expect(find.text('Press de banca'), findsOneWidget);
    expect(find.text('10 reps × 40 kg'), findsOneWidget);
    expect(find.text('8 reps × 42.5 kg'), findsOneWidget);
    expect(find.text('40 s'), findsOneWidget);
  });

  testWidgets('carga más sesiones con "Ver más"', (tester) async {
    repo.all = [for (var i = 0; i < 25; i++) session(i)];
    await openProgress(tester);

    final more = find.text('Ver más');
    // La lista vertical de la pestaña (las pestañas también se desplazan).
    final list = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    await tester.scrollUntilVisible(more, 300, scrollable: list);
    await tester.pumpAndSettle();
    await tester.ensureVisible(more);
    await tester.pumpAndSettle();
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(repo.befores, [null, repo.all[19].finishedAt]);
    expect(find.text('Ver más'), findsNothing);
  });

  testWidgets('sin entrenamientos invita a ir a las rutinas', (tester) async {
    repo.statsValue = const WorkoutStats(weekGoal: 3);
    await openProgress(tester);
    expect(find.text('0/3'), findsOneWidget);
    expect(find.text('Aún no has registrado entrenamientos'), findsOneWidget);
    expect(find.text('Ir a mis rutinas'), findsOneWidget);
  });

  test('textos', () {
    expect(minutesText(48), '48 min');
    expect(minutesText(65), '1 h 05 min');
    expect(shortDate(DateTime(2026, 12, 7)), '7 dic');
    expect(sessionDate(DateTime(2026, 12, 13, 7, 5)), 'Dom 13 dic · 07:05');
    expect(
      SessionSheet.setText(const SetLog(reps: 12, weightKg: 50)),
      '12 reps × 50 kg',
    );
    expect(SessionSheet.setText(const SetLog(reps: 15)), '15 reps');
  });
}
