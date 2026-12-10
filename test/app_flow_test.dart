import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/app.dart';
import 'package:gym_app/core/network/api_exception.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/auth/domain/app_user.dart';

const ana = AppUser(
  id: '1',
  email: 'ana@correo.com',
  role: UserRole.client,
  firstName: 'Ana',
  lastName: 'Pérez',
);

class FakeAuthRepository implements AuthRepository {
  AppUser? saved;
  RegisterData? registered;
  bool loggedOut = false;

  @override
  Future<AppUser?> restoreSession() async => saved;

  @override
  Future<AppUser> login({
    required String email,
    required String password,
  }) async {
    if (password != 'Clave1234') {
      throw const ApiException(
        'INVALID_CREDENTIALS',
        'Correo o contraseña incorrectos',
        statusCode: 401,
      );
    }
    return ana;
  }

  @override
  Future<AppUser> register(RegisterData data) async {
    registered = data;
    return ana;
  }

  @override
  Future<void> logout() async => loggedOut = true;

  @override
  Future<AppUser> me() async => saved ?? ana;
}

void main() {
  late FakeAuthRepository repo;

  Future<void> startApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
        child: const GymApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  setUp(() => repo = FakeAuthRepository());

  testWidgets('sin sesión muestra el login y valida los campos', (
    tester,
  ) async {
    await startApp(tester);
    expect(find.text('Bienvenido'), findsOneWidget);

    await tapText(tester, 'Ingresar');
    expect(find.text('Ingresa tu correo'), findsOneWidget);
    expect(find.text('Ingresa tu contraseña'), findsOneWidget);
  });

  testWidgets('credenciales incorrectas muestran el mensaje de la API', (
    tester,
  ) async {
    await startApp(tester);
    await tester.enterText(field('Correo'), 'ana@correo.com');
    await tester.enterText(field('Contraseña'), 'Otra12345');
    await tapText(tester, 'Ingresar');

    expect(find.text('Correo o contraseña incorrectos'), findsOneWidget);
    expect(find.text('Bienvenido'), findsOneWidget);
  });

  testWidgets('login correcto lleva al inicio y cerrar sesión vuelve', (
    tester,
  ) async {
    await startApp(tester);
    await tester.enterText(field('Correo'), 'ana@correo.com');
    await tester.enterText(field('Contraseña'), 'Clave1234');
    await tapText(tester, 'Ingresar');

    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(find.text('Aún no tienes un plan activo'), findsOneWidget);

    await tester.tap(find.byTooltip('Cerrar sesión'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Cerrar sesión');

    expect(repo.loggedOut, isTrue);
    expect(find.text('Bienvenido'), findsOneWidget);
  });

  testWidgets(
    'con sesión guardada entra directo; el personal ve administración',
    (tester) async {
      repo.saved = const AppUser(
        id: '9',
        email: 'admin@gym.local',
        role: UserRole.admin,
        firstName: 'Administrador',
        lastName: 'Gimnasio',
      );
      await startApp(tester);

      expect(find.text('Hola, Administrador'), findsOneWidget);
      expect(find.text('ADMINISTRACIÓN'), findsOneWidget);
      expect(find.text('Planes y precios'), findsOneWidget);
    },
  );

  testWidgets('registro valida y envía el celular limpio', (tester) async {
    await startApp(tester);
    await tapText(tester, 'Regístrate');
    expect(find.text('Crea tu cuenta'), findsOneWidget);

    await tester.enterText(field('Nombre'), ' Ana ');
    await tester.enterText(field('Apellido'), 'Pérez');
    await tester.enterText(field('Correo'), 'ana@correo.com');
    await tester.enterText(field('Celular'), '300 123 4567');
    await tester.enterText(field('Contraseña'), 'Clave1234');
    await tester.enterText(field('Confirmar contraseña'), 'Clave9999');
    await tapText(tester, 'Crear cuenta');

    expect(find.text('Las contraseñas no coinciden'), findsOneWidget);
    expect(find.text('Debes aceptar para crear tu cuenta'), findsOneWidget);
    expect(repo.registered, isNull);

    await tester.enterText(field('Confirmar contraseña'), 'Clave1234');
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tapText(tester, 'Crear cuenta');

    expect(repo.registered?.firstName, 'Ana');
    expect(repo.registered?.phone, '3001234567');
    expect(find.text('Hola, Ana'), findsOneWidget);
  });
}
