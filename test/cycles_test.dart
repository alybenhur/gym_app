import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/app.dart';
import 'package:gym_app/core/network/api_exception.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/cycles/data/cycles_repository.dart';
import 'package:gym_app/features/cycles/domain/cycle_models.dart';
import 'package:gym_app/features/cycles/presentation/cycle_detail_page.dart';
import 'package:gym_app/features/cycles/presentation/cycles_view.dart';
import 'package:gym_app/features/measurements/data/measurements_repository.dart';
import 'package:gym_app/features/measurements/domain/measurement_models.dart';
import 'package:gym_app/features/routines/data/routines_repository.dart';
import 'package:gym_app/features/routines/domain/routine_models.dart';
import 'package:gym_app/features/workout/data/workouts_repository.dart';

import 'app_flow_test.dart' show FakeAuthRepository;
import 'measurements_test.dart'
    show FakeMeasurementsRepository, FakeStrengthRepository;
import 'routines_test.dart' show FakeRoutinesRepository, clientWithProfile;

Map<String, dynamic> cycleJson({
  String id = 'c1',
  String name = 'Bloque pecho',
  String status = 'ACTIVE',
  String verdict = 'ABOVE_EXPECTED',
  double? weekly = 1.8,
  int? adherence = 88,
}) => {
  'id': id,
  'name': name,
  'routineIds': ['r1'],
  'routineNames': ['Pecho'],
  'startDay': '2026-11-16',
  'endDay': '2027-01-10',
  'weeks': 8,
  'status': status,
  'weekNumber': 4,
  'adherencePct': adherence,
  'avgWeeklyPct': weekly,
  'expectedWeeklyPct': 0.75,
  'measureChanges': [
    {
      'field': 'weightKg',
      'from': 60,
      'to': 61.5,
      'change': 1.5,
      'significant': true,
    },
    {
      'field': 'waistCm',
      'from': 75,
      'to': 75.3,
      'change': 0.3,
      'significant': false,
    },
  ],
  'verdict': verdict,
  'suggestions': [
    {
      'id': 'add-set.r1.b',
      'kind': 'ADD_SET',
      'title': 'Una serie más en Press de banca',
      'message': 'Press de banca casi no avanza.',
      'action': {
        'type': 'ADD_SET',
        'routineId': 'r1',
        'routineName': 'Pecho',
        'exerciseId': 'b',
        'fromSets': 3,
        'toSets': 4,
      },
    },
    {
      'id': 'deload',
      'kind': 'DELOAD',
      'title': 'Haz una semana de descarga',
      'message': 'Durante una semana haz la mitad de las series.',
    },
  ],
  'report': {
    'daysElapsed': 28,
    'adherence': {'sessions': 7, 'planned': 8, 'pct': adherence},
    'strength': {
      'exercises': [
        {
          'exerciseId': 'b',
          'name': 'Press de banca',
          'firstKg': 53.5,
          'lastKg': 61.5,
          'changePct': 15,
          'weeklyPct': 4.29,
        },
      ],
      'avgWeeklyPct': weekly,
      'expectedWeeklyPct': 0.75,
    },
    'measurements': {
      'fromDay': '2026-11-13',
      'toDay': '2026-12-12',
      'changes': [],
    },
    'verdict': verdict,
    'message': 'Tu fuerza sube al ritmo esperado o más rápido.',
    'bodyReading': 'Subiste de peso sin aumentar la cintura.',
  },
};

class FakeCyclesRepository extends CyclesRepository {
  FakeCyclesRepository() : super(Dio());

  List<Map<String, dynamic>> rows = [];
  final created = <Map<String, Object>>[];
  final closed = <String?>[];
  final applied = <String>[];
  ApiException? createError;

  @override
  Future<List<CycleSummary>> list() async => [
    for (final r in rows) CycleSummary.fromJson(r),
  ];

  @override
  Future<CycleDetail> get(String id) async =>
      CycleDetail.fromJson(rows.firstWhere((r) => r['id'] == id));

  @override
  Future<CycleDetail> create({
    required String name,
    required List<String> routineIds,
    int weeks = 8,
  }) async {
    if (createError != null) throw createError!;
    created.add({'name': name, 'routineIds': routineIds, 'weeks': weeks});
    final json = cycleJson(
      id: 'c9',
      name: name,
      verdict: 'TOO_EARLY',
      weekly: null,
    );
    rows.insert(0, json);
    return CycleDetail.fromJson(json);
  }

  @override
  Future<CycleDetail> close(String id, {String? notes}) async {
    closed.add(notes);
    final json = rows.firstWhere((r) => r['id'] == id)
      ..['status'] = 'CLOSED'
      ..['notes'] = notes;
    return CycleDetail.fromJson(json);
  }

  @override
  Future<CycleDetail> applySuggestion(String id, String suggestionId) async {
    applied.add(suggestionId);
    final json = rows.firstWhere((r) => r['id'] == id);
    (json['suggestions'] as List).removeWhere(
      (x) => (x as Map)['id'] == suggestionId,
    );
    return CycleDetail.fromJson(json);
  }

  @override
  Future<void> delete(String id) async =>
      rows.removeWhere((r) => r['id'] == id);
}

class _RoutinesWithTwo extends FakeRoutinesRepository {
  @override
  Future<List<RoutineSummary>> list() async => const [
    RoutineSummary(
      id: 'r1',
      name: 'Torso',
      daysOfWeek: [1, 4],
      exerciseCount: 5,
      estimatedTotalMin: 50,
    ),
    RoutineSummary(
      id: 'r2',
      name: 'Libre',
      daysOfWeek: [],
      exerciseCount: 3,
      estimatedTotalMin: 30,
    ),
  ];
}

void main() {
  group('modelos', () {
    test('lee el informe y los cambios de medidas', () {
      final c = CycleDetail.fromJson(cycleJson());
      final add = c.suggestions.first;
      expect(add.kind, SuggestionKind.addSet);
      expect(add.changesRoutine, isTrue);
      expect((add.action! as AddSetAction).toSets, 4);
      expect(c.suggestions.last.action, isNull);
      expect(c.summary.verdict, CycleVerdict.aboveExpected);
      expect(c.summary.change(Measure.weight)!.text, '+1,5 kg');
      expect(c.summary.change(Measure.waist)!.text, 'Sin cambio');
      expect(c.sessions, 7);
      expect(c.plannedSessions, 8);
      expect(c.exercises.single.lastKg, 61.5);
      expect(pctText(1.8, decimals: 2), '+1,80 %');
      expect(pctText(-0.5), '−0,5 %');
    });

    test('el de mayor progreso solo entre ciclos comparables', () {
      CycleSummary s(String id, String verdict, double? w) =>
          CycleSummary.fromJson(cycleJson(id: id, verdict: verdict, weekly: w));
      expect(bestCycleId([s('a', 'ON_TRACK', 0.5)]), isNull);
      expect(
        bestCycleId([
          s('a', 'ON_TRACK', 0.5),
          s('b', 'LOW_ADHERENCE', 3),
          s('c', 'ABOVE_EXPECTED', 1.2),
        ]),
        'c',
      );
    });
  });

  group('pantallas', () {
    late FakeCyclesRepository cycles;

    Future<void> openCycles(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              FakeAuthRepository()..saved = clientWithProfile,
            ),
            workoutsRepositoryProvider.overrideWithValue(
              FakeStrengthRepository(),
            ),
            measurementsRepositoryProvider.overrideWithValue(
              FakeMeasurementsRepository(),
            ),
            routinesRepositoryProvider.overrideWithValue(_RoutinesWithTwo()),
            cyclesRepositoryProvider.overrideWithValue(cycles),
          ],
          child: const GymApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mi progreso'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ciclos'));
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    setUp(() => cycles = FakeCyclesRepository());

    testWidgets('inicia un ciclo con las rutinas que tienen días', (
      tester,
    ) async {
      await openCycles(tester);
      expect(find.text('Mide qué rutina te funciona'), findsOneWidget);
      await tap(tester, find.byKey(const Key('cycles.start')));

      // Por defecto: 8 semanas y solo las rutinas con días.
      final torso = find.byKey(const Key('cycle.routine.r1'));
      final libre = find.byKey(const Key('cycle.routine.r2'));
      expect(tester.widget<CheckboxListTile>(torso).value, isTrue);
      expect(tester.widget<CheckboxListTile>(libre).value, isFalse);
      await tap(tester, find.text('6 sem'));
      await tester.enterText(find.byKey(const Key('cycle.name')), 'Volumen');
      await tap(tester, find.byKey(const Key('cycle.save')));

      expect(cycles.created.single, {
        'name': 'Volumen',
        'routineIds': ['r1'],
        'weeks': 6,
      });
      // Abre el informe del ciclo nuevo.
      expect(find.text('Aún es pronto'), findsOneWidget);
      expect(find.byKey(const Key('cycle.close')), findsOneWidget);
    });

    testWidgets('informe, comparación y cierre del ciclo', (tester) async {
      cycles.rows = [
        cycleJson(),
        cycleJson(
          id: 'c0',
          name: 'Bloque anterior',
          status: 'CLOSED',
          verdict: 'STALLED',
          weekly: 0.1,
        ),
      ];
      await openCycles(tester);
      expect(find.byKey(const Key('cycles.open')), findsOneWidget);
      expect(find.text('Semana 4 de 8'), findsOneWidget);
      // El de mayor progreso entre los comparables.
      expect(find.byKey(const Key('cycles.best')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Estancado'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(CyclesView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Estancado'), findsOneWidget);

      await tester.fling(find.byType(CyclesView), const Offset(0, 800), 1000);
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('cycles.open')));
      expect(find.text('Progreso muy bueno'), findsOneWidget);
      final list = find
          .descendant(
            of: find.byType(CycleDetailPage),
            matching: find.byType(Scrollable),
          )
          .first;
      for (final text in [
        '7 de 8 sesiones planeadas, según los días de tus rutinas.',
        '+15,0 %',
        '+1,5 kg',
        'Subiste de peso sin aumentar la cintura.',
      ]) {
        await tester.scrollUntilVisible(find.text(text), 200, scrollable: list);
        expect(find.text(text), findsOneWidget);
      }
      // Vuelve arriba, donde están las sugerencias.
      await tester.fling(list, const Offset(0, 3000), 3000);
      await tester.pumpAndSettle();

      // Sugerencias: se aplica la serie extra y desaparece de la lista.
      expect(find.text('Qué ajustar'), findsOneWidget);
      expect(find.text('Haz una semana de descarga'), findsOneWidget);
      await tester.tap(find.byKey(const Key('suggestion.apply.add-set.r1.b')));
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('suggestion.confirm')));
      expect(cycles.applied, ['add-set.r1.b']);
      expect(find.text('Cambio aplicado a tu rutina'), findsOneWidget);
      expect(find.text('Una serie más en Press de banca'), findsNothing);

      await tap(tester, find.byKey(const Key('cycle.close')));
      await tester.enterText(
        find.byKey(const Key('cycle.closeNotes')),
        'Me sentí fuerte',
      );
      await tap(tester, find.byKey(const Key('cycle.confirmClose')));
      expect(cycles.closed, ['Me sentí fuerte']);
      expect(find.byKey(const Key('cycle.close')), findsNothing);
      expect(find.text('“Me sentí fuerte”'), findsOneWidget);
    });
  });
}
