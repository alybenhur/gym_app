import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gym_app/core/router/app_router.dart';
import 'package:gym_app/core/theme/app_theme.dart';
import 'package:gym_app/features/exercises/data/exercises_repository.dart';
import 'package:gym_app/features/exercises/domain/exercise_models.dart';
import 'package:gym_app/features/exercises/presentation/catalog_page.dart';
import 'package:gym_app/features/exercises/presentation/exercise_detail_page.dart';
import 'package:gym_app/features/exercises/presentation/exercise_list_page.dart';
import 'package:gym_app/features/exercises/presentation/exercise_form_page.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/auth/domain/app_user.dart';

import 'app_flow_test.dart' show FakeAuthRepository, ana;
import 'clients_test.dart' show admin;

const quads = MuscleRef(id: 'm1', name: 'Cuádriceps', slug: 'cuadriceps');
const glutes = MuscleRef(id: 'm2', name: 'Glúteo mayor', slug: 'gluteo-mayor');
const hams = MuscleRef(
  id: 'm3',
  name: 'Isquiotibiales',
  slug: 'isquiotibiales',
);

const squat = ExerciseSummary(
  id: 'e1',
  name: 'Sentadilla con peso corporal',
  group: MuscleGroup.quadriceps,
  difficulty: Difficulty.beginner,
  equipment: [Equipment.bodyweight],
  primaryMuscles: [quads, glutes],
);
const press = ExerciseSummary(
  id: 'e2',
  name: 'Prensa de piernas',
  group: MuscleGroup.quadriceps,
  difficulty: Difficulty.beginner,
  equipment: [Equipment.machine],
  primaryMuscles: [quads],
);

class FakeExercisesRepository extends ExercisesRepository {
  FakeExercisesRepository() : super(Dio());

  final calls = <Map<String, Object?>>[];

  @override
  Future<List<GroupCount>> groups() async => [
    for (final g in MuscleGroup.values)
      GroupCount(g, g == MuscleGroup.quadriceps ? 5 : 2),
  ];

  @override
  Future<List<ExerciseSummary>> list({
    MuscleGroup? group,
    String query = '',
    Equipment? equipment,
    Difficulty? difficulty,
    String? muscle,
    bool includeInactive = false,
  }) async {
    calls.add({
      'group': group,
      'q': query,
      'equipment': equipment,
      'difficulty': difficulty,
    });
    var rows = [squat, press];
    if (equipment != null) {
      rows = rows.where((e) => e.equipment.contains(equipment)).toList();
    }
    if (query.isNotEmpty) {
      rows = rows
          .where((e) => e.name.toLowerCase().contains(query.toLowerCase()))
          .toList();
    }
    return rows;
  }

  @override
  Future<ExerciseDetail> get(String id) async => const ExerciseDetail(
    id: 'e1',
    name: 'Sentadilla con peso corporal',
    group: MuscleGroup.quadriceps,
    difficulty: Difficulty.beginner,
    equipment: [Equipment.bodyweight],
    primaryMuscles: [quads, glutes],
    secondaryMuscles: [hams],
    instructions: [
      'Pies al ancho de los hombros',
      'Lleva la cadera atrás y abajo',
      'Baja hasta que los muslos queden paralelos',
    ],
    commonMistakes: ['Levantar los talones'],
    tips: ['Lleva los brazos al frente'],
    contraindications: ['Rodilla'],
    contraindicationCodes: ['KNEE'],
  );

  Map<String, dynamic>? created;
  Map<String, dynamic>? updated;

  @override
  Future<List<Muscle>> muscles() async => const [
    Muscle(id: 'm1', name: 'Cuádriceps', slug: 'cuadriceps'),
    Muscle(id: 'm2', name: 'Glúteo mayor', slug: 'gluteo-mayor'),
    Muscle(id: 'm3', name: 'Isquiotibiales', slug: 'isquiotibiales'),
  ];

  @override
  Future<ExerciseDetail> create(Map<String, dynamic> fields) async {
    created = fields;
    return get('nuevo');
  }

  @override
  Future<ExerciseDetail> update(String id, Map<String, dynamic> fields) async {
    updated = {'id': id, ...fields};
    return get(id);
  }

  @override
  Future<Muscle> muscle(String slug) async => const Muscle(
    name: 'Cuádriceps',
    slug: 'cuadriceps',
    group: MuscleGroup.quadriceps,
    description: 'Cuatro músculos de la parte frontal del muslo.',
    functions: ['Extiende la rodilla'],
  );
}

Widget routerApp(
  FakeExercisesRepository repo, {
  String initial = '/',
  AppUser? me,
}) {
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(path: '/', builder: (_, _) => const CatalogPage()),
      GoRoute(
        path: '${Routes.exercises}/group/:group',
        builder: (_, s) => ExerciseListPage(
          group: MuscleGroup.parse(s.pathParameters['group'])!,
        ),
      ),
      GoRoute(
        path: '${Routes.exercises}/:id',
        builder: (_, s) =>
            ExerciseDetailPage(exerciseId: s.pathParameters['id']!),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      exercisesRepositoryProvider.overrideWithValue(repo),
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository()..saved = me ?? ana,
      ),
    ],
    child: MaterialApp.router(
      theme: AppTheme.dark,
      routerConfig: router,
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    ),
  );
}

void main() {
  setUp(() {});

  testWidgets('las categorías llevan a su lista de ejercicios', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = FakeExercisesRepository();
    await tester.pumpWidget(routerApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Pecho'), findsOneWidget);
    expect(find.text('5 ejercicios'), findsOneWidget);
    await tester.tap(find.text('Cuádriceps'));
    await tester.pumpAndSettle();

    expect(repo.calls.last['group'], MuscleGroup.quadriceps);
    expect(find.text('Sentadilla con peso corporal'), findsOneWidget);
    expect(find.text('Prensa de piernas'), findsOneWidget);
  });

  testWidgets('la búsqueda general muestra resultados', (tester) async {
    final repo = FakeExercisesRepository();
    await tester.pumpWidget(routerApp(repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'prensa');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Prensa de piernas'), findsOneWidget);
    expect(find.text('Pecho'), findsNothing);
  });

  testWidgets('la lista filtra por equipo y dificultad', (tester) async {
    final repo = FakeExercisesRepository();
    await tester.pumpWidget(
      routerApp(repo, initial: '${Routes.exercises}/group/QUADRICEPS'),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Equipo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Máquina').last);
    await tester.pumpAndSettle();
    expect(repo.calls.last['equipment'], Equipment.machine);
    expect(find.text('Sentadilla con peso corporal'), findsNothing);

    await tester.tap(find.text('Intermedio'));
    await tester.pumpAndSettle();
    expect(repo.calls.last['difficulty'], Difficulty.intermediate);
  });

  testWidgets('el detalle muestra pasos, músculos y precauciones', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      routerApp(FakeExercisesRepository(), initial: '${Routes.exercises}/e1'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sentadilla con peso corporal'), findsOneWidget);
    expect(find.text('Animación próximamente'), findsOneWidget);

    // La lista construye solo lo cercano a la pantalla: se desplaza por secciones.
    final list = find.byType(Scrollable).first;
    Future<void> scrollTo(Finder f) =>
        tester.scrollUntilVisible(f, 200, scrollable: list);

    await scrollTo(find.text('Isquiotibiales'));
    await tester.tap(find.text('Cuádriceps'));
    await tester.pumpAndSettle();
    expect(find.text('Extiende la rodilla'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // cierra la hoja
    await tester.pumpAndSettle();

    await scrollTo(find.text('Lleva la cadera atrás y abajo'));
    await scrollTo(find.text('Levantar los talones'));
    await scrollTo(find.textContaining('Precaución'));
    expect(find.textContaining('lesión de: rodilla'), findsOneWidget);
  });

  testWidgets('solo el administrador ve editar y subir animación', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      routerApp(FakeExercisesRepository(), initial: '${Routes.exercises}/e1'),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Editar ejercicio'), findsNothing);
    expect(find.text('Subir animación'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      routerApp(
        FakeExercisesRepository(),
        initial: '${Routes.exercises}/e1',
        me: admin,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Editar ejercicio'), findsOneWidget);
    expect(find.text('Subir animación'), findsOneWidget);
  });

  Widget formApp(FakeExercisesRepository repo, Widget page) => ProviderScope(
    overrides: [exercisesRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(
      theme: AppTheme.dark,
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: page,
    ),
  );

  testWidgets('el formulario crea un ejercicio con sus datos', (tester) async {
    tester.view.physicalSize = const Size(1170, 4000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = FakeExercisesRepository();
    await tester.pumpWidget(
      formApp(repo, const ExerciseFormPage(initialGroup: MuscleGroup.glutes)),
    );
    await tester.pumpAndSettle();
    final list = find.byType(Scrollable).first;
    // Desplaza hasta que aparezca el texto (puede haber varios, p. ej. el mismo
    // músculo en principales y secundarios) y toca el primero.
    Future<void> tapText(String text) async {
      for (var i = 0; i < 30 && find.text(text).evaluate().isEmpty; i++) {
        await tester.drag(list, const Offset(0, -200));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text(text).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).first);
      await tester.pumpAndSettle();
    }

    // Sin músculo principal ni pasos no guarda.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre'),
      'Puente a una pierna',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.created, isNull);

    await tapText('Por tiempo');
    await tapText('Banda elástica');
    await tapText('Glúteo mayor');
    final steps = find.widgetWithText(TextFormField, 'Cómo hacerlo');
    await tester.scrollUntilVisible(steps, 200, scrollable: list);
    await tester.enterText(
      steps,
      'Acuéstate boca arriba\n\nSube la cadera con una pierna',
    );
    await tapText('Rodilla');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(repo.created, isNotNull);
    expect(repo.created, containsPair('name', 'Puente a una pierna'));
    expect(repo.created, containsPair('muscleGroup', 'GLUTES'));
    expect(repo.created, containsPair('primaryMuscles', ['m2']));
    expect(repo.created, containsPair('mode', 'TIME'));
    expect(repo.created, containsPair('equipment', ['BAND']));
    expect(repo.created, containsPair('contraindications', ['KNEE']));
    expect(repo.created!['instructions'], [
      'Acuéstate boca arriba',
      'Sube la cadera con una pierna',
    ]);
  });

  testWidgets('al editar, el formulario trae los datos actuales', (
    tester,
  ) async {
    final repo = FakeExercisesRepository();
    final current = await repo.get('e1');
    await tester.pumpWidget(formApp(repo, ExerciseFormPage(exercise: current)));
    await tester.pumpAndSettle();
    expect(find.text('Editar ejercicio'), findsOneWidget);
    expect(find.text('Sentadilla con peso corporal'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre'),
      'Sentadilla libre',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.updated, containsPair('id', 'e1'));
    expect(repo.updated, containsPair('name', 'Sentadilla libre'));
    expect(repo.updated, containsPair('primaryMuscles', ['m1', 'm2']));
    expect(repo.updated, containsPair('contraindications', ['KNEE']));
  });
}
