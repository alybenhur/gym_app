import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/app.dart';
import 'package:gym_app/core/network/api_exception.dart';
import 'package:gym_app/core/router/app_router.dart';
import 'package:gym_app/core/theme/app_theme.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/auth/domain/app_user.dart';
import 'package:gym_app/features/check_in/data/check_in_repository.dart';
import 'package:gym_app/features/check_in/domain/check_in_models.dart';
import 'package:gym_app/features/check_in/presentation/check_in_result_view.dart';
import 'package:gym_app/features/check_in/presentation/manual_check_in_page.dart';
import 'package:gym_app/features/check_in/presentation/my_qr_page.dart';

import 'app_flow_test.dart' show FakeAuthRepository, ana;

const pedro = CheckInPerson(id: '7', firstName: 'Pedro', lastName: 'Gómez');

class FakeCheckInRepository extends CheckInRepository {
  FakeCheckInRepository() : super(Dio());

  int qrCalls = 0;
  String? manualUserId;

  @override
  Future<QrToken> qrToken() async => QrToken('qr-${++qrCalls}', 60);

  @override
  Future<CheckInResult> manual(String userId) async {
    manualUserId = userId;
    return const CheckInResult(
      allowed: true,
      code: CheckInCode.allowed,
      message: 'Ingreso registrado',
      person: pedro,
      source: CheckInSource.entryPack,
      entriesRemaining: 4,
    );
  }

  @override
  Future<List<AppUser>> searchClients(String query) async => const [
    AppUser(
      id: '7',
      email: 'pedro@correo.com',
      role: UserRole.client,
      firstName: 'Pedro',
      lastName: 'Gómez',
      phone: '3001112233',
    ),
  ];
}

Widget wrap(Widget child, {List overrides = const []}) => ProviderScope(
  overrides: [...overrides],
  child: MaterialApp(
    theme: AppTheme.dark,
    locale: const Locale('es'),
    supportedLocales: const [Locale('es')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(body: child),
  ),
);

void main() {
  group('Resultado del escaneo', () {
    testWidgets('permitido muestra nombre y tipo de acceso', (tester) async {
      await tester.pumpWidget(
        wrap(
          CheckInResultView(
            result: CheckInResult(
              allowed: true,
              code: CheckInCode.allowed,
              message: 'Ingreso registrado',
              person: pedro,
              source: CheckInSource.trial,
              accessUntil: DateTime(2026, 12, 14, 23, 59),
            ),
          ),
        ),
      );
      expect(find.text('Ingreso permitido'), findsOneWidget);
      expect(find.text('Pedro Gómez'), findsOneWidget);
      expect(find.text('Prueba gratis'), findsOneWidget);
      expect(find.textContaining('Acceso hasta el'), findsOneWidget);
    });

    testWidgets('sin acceso indica que debe pagar', (tester) async {
      await tester.pumpWidget(
        wrap(
          const CheckInResultView(
            result: CheckInResult(
              allowed: false,
              code: CheckInCode.noAccess,
              message: 'Sin plan activo ni entradas disponibles',
              person: pedro,
            ),
          ),
        ),
      );
      expect(find.text('Ingreso rechazado'), findsOneWidget);
      expect(
        find.text('Debe pagar un plan o pase para ingresar'),
        findsOneWidget,
      );
    });

    testWidgets('QR vencido muestra el mensaje de la API', (tester) async {
      await tester.pumpWidget(
        wrap(
          const CheckInResultView(
            error: ApiException('INVALID_QR', 'Código QR inválido o vencido.'),
          ),
        ),
      );
      expect(find.text('QR no válido'), findsOneWidget);
      expect(find.text('Código QR inválido o vencido.'), findsOneWidget);
    });
  });

  testWidgets('el QR del cliente se renueva antes de vencer', (tester) async {
    final repo = FakeCheckInRepository();
    final auth = FakeAuthRepository()..saved = ana;
    await tester.pumpWidget(
      wrap(
        const MyQrPage(),
        overrides: [
          checkInRepositoryProvider.overrideWithValue(repo),
          authRepositoryProvider.overrideWithValue(auth),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('qr')), findsOneWidget);
    expect(find.text('Muestra este código en recepción'), findsOneWidget);
    expect(find.textContaining('Se actualiza en'), findsOneWidget);
    expect(repo.qrCalls, 1);

    // 60 s de vigencia: se pide uno nuevo cuando faltan 8.
    for (var i = 0; i < 53; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(repo.qrCalls, 2);

    await tester.pumpWidget(const SizedBox()); // detiene el temporizador
  });

  testWidgets('recepción registra un ingreso sin QR', (tester) async {
    final repo = FakeCheckInRepository();
    await tester.pumpWidget(
      wrap(
        const ManualCheckInPage(),
        overrides: [checkInRepositoryProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pedro Gómez'), findsOneWidget);
    await tester.tap(find.text('Pedro Gómez'));
    await tester.pumpAndSettle();
    expect(find.text('¿Registrar el ingreso de Pedro Gómez?'), findsOneWidget);

    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    expect(repo.manualUserId, '7');
    expect(find.text('Ingreso permitido'), findsOneWidget);
    expect(find.text('Le quedan 4 entradas'), findsOneWidget);
  });

  testWidgets('un cliente no puede abrir el escáner', (tester) async {
    final auth = FakeAuthRepository()..saved = ana;
    final container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(auth)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const GymApp()),
    );
    await tester.pumpAndSettle();

    container.read(routerProvider).go(Routes.scan);
    await tester.pumpAndSettle();
    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(find.text('Escanear ingreso'), findsNothing);
  });
}
