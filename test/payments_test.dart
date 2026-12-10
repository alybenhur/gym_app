import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gym_app/app.dart';
import 'package:gym_app/core/router/app_router.dart';
import 'package:gym_app/core/theme/app_theme.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/auth/domain/app_user.dart';
import 'package:gym_app/features/check_in/data/check_in_repository.dart';
import 'package:gym_app/features/check_in/domain/check_in_models.dart';
import 'package:gym_app/features/check_in/presentation/check_in_result_view.dart';
import 'package:gym_app/features/payments/data/payments_repository.dart';
import 'package:gym_app/features/payments/domain/payment_models.dart';
import 'package:gym_app/features/payments/presentation/new_payment_page.dart';
import 'package:gym_app/features/payments/presentation/plans_admin_page.dart';
import 'package:gym_app/shared/format.dart';

import 'app_flow_test.dart' show FakeAuthRepository;
import 'check_in_test.dart' show FakeCheckInRepository;

const monthly = Plan(
  id: 'p1',
  name: 'Mensualidad',
  type: PlanType.monthly,
  price: 100000,
  months: 1,
);
const dayPass = Plan(
  id: 'p2',
  name: 'Pase diario',
  type: PlanType.dayPass,
  price: 12000,
);
const pack = Plan(
  id: 'p3',
  name: 'Paquete 10 entradas',
  type: PlanType.entryPack,
  price: 90000,
  entries: 10,
  validityDays: 30,
);

class FakePaymentsRepository extends PaymentsRepository {
  FakePaymentsRepository() : super(Dio());

  List<Plan> current = [monthly, dayPass, pack];
  Map<String, Object?>? paid;
  Map<String, dynamic>? updated;

  @override
  Future<List<Plan>> plans({bool includeInactive = false}) async => current;

  @override
  Future<Plan> updatePlan(String id, Map<String, dynamic> fields) async {
    updated = {'id': id, ...fields};
    return current.firstWhere((p) => p.id == id);
  }

  @override
  Future<PaymentResult> pay({
    required String userId,
    required String planId,
    required PaymentMethod method,
    String? reference,
  }) async {
    paid = {
      'userId': userId,
      'planId': planId,
      'method': method,
      'reference': reference,
    };
    return PaymentResult(
      PaymentRecord(
        id: 'pay1',
        amount: 90000,
        method: method,
        planName: 'Paquete 10 entradas',
        planType: PlanType.entryPack,
      ),
      AppUser(
        id: userId,
        email: 'pedro@correo.com',
        role: UserRole.client,
        firstName: 'Pedro',
        lastName: 'Gómez',
        membership: const Membership(entriesAvailable: 10),
      ),
    );
  }
}

Widget localized(Widget child) => MaterialApp(
  theme: AppTheme.dark,
  locale: const Locale('es'),
  supportedLocales: const [Locale('es')],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: child,
);

void main() {
  test('formato de pesos colombianos', () {
    expect(formatCop(0), r'$ 0');
    expect(formatCop(12000), r'$ 12.000');
    expect(formatCop(100000), r'$ 100.000');
    expect(formatCop(1250000), r'$ 1.250.000');
  });

  test('resumen de cada tipo de plan', () {
    expect(monthly.summary, '1 mes calendario');
    expect(dayPass.summary, 'Válido el día de la compra');
    expect(pack.summary, '10 entradas · vigencia de 30 días');
  });

  testWidgets('recepción registra el pago de un paquete por transferencia', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final payments = FakePaymentsRepository();
    bool? created;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async =>
                    created = await context.push<bool>('/new'),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
        GoRoute(path: '/new', builder: (_, _) => const NewPaymentPage()),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          paymentsRepositoryProvider.overrideWithValue(payments),
          checkInRepositoryProvider.overrideWithValue(FakeCheckInRepository()),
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
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    // Sin cliente ni plan no se puede registrar.
    final submit = find.widgetWithText(FilledButton, 'Registrar pago');
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    await tester.tap(find.text('Elegir cliente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedro Gómez'));
    await tester.pumpAndSettle();

    // El formulario es más alto que la pantalla: se desplaza hasta cada opción.
    Future<void> tapVisible(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tapVisible(find.text('Paquete 10 entradas'));
    await tapVisible(find.text('Transferencia'));
    // ListView construye solo lo cercano a la pantalla: se desplaza hasta el campo.
    final reference = find.byType(TextField);
    await tester.scrollUntilVisible(
      reference,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(reference, 'TRX-778');

    await tester.tap(find.text(r'Registrar pago · $ 90.000'));
    await tester.pumpAndSettle();
    expect(find.textContaining(r'$ 90.000 en transferencia'), findsOneWidget);
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();

    expect(payments.paid, {
      'userId': '7',
      'planId': 'p3',
      'method': PaymentMethod.transfer,
      'reference': 'TRX-778',
    });
    expect(find.text('Pago registrado'), findsOneWidget);
    expect(find.text('10 entradas disponibles'), findsOneWidget);

    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(created, isTrue);
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('el administrador cambia un precio', (tester) async {
    final payments = FakePaymentsRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [paymentsRepositoryProvider.overrideWithValue(payments)],
        child: localized(const PlansAdminPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(r'$ 12.000'), findsOneWidget);

    await tester.tap(find.text('Pase diario'));
    await tester.pumpAndSettle();
    expect(find.text('Editar plan'), findsOneWidget);
    // Un pase diario no tiene meses ni entradas.
    expect(find.text('Número de entradas'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Precio'),
      '15000',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(payments.updated, containsPair('price', 15000));
    expect(payments.updated, containsPair('id', 'p2'));
    expect(find.text('Planes y precios'), findsOneWidget);
  });

  testWidgets('un ingreso rechazado ofrece registrar el pago', (tester) async {
    var paid = false;
    await tester.pumpWidget(
      localized(
        Scaffold(
          body: CheckInResultView(
            result: const CheckInResult(
              allowed: false,
              code: CheckInCode.noAccess,
              message: 'Sin plan',
              person: CheckInPerson(
                id: '7',
                firstName: 'Pedro',
                lastName: 'Gómez',
              ),
            ),
            onDone: () {},
            onPay: () => paid = true,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Registrar pago'));
    expect(paid, isTrue);
    expect(find.text('Cerrar'), findsOneWidget);
  });

  testWidgets('clientes y recepción no entran a planes y precios', (
    tester,
  ) async {
    Future<void> tryOpen(
      AppUser user,
      String route,
      String expectedTitle,
    ) async {
      final auth = FakeAuthRepository()..saved = user;
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          paymentsRepositoryProvider.overrideWithValue(
            FakePaymentsRepository(),
          ),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const GymApp()),
      );
      await tester.pumpAndSettle();
      container.read(routerProvider).go(route);
      await tester.pumpAndSettle();
      expect(
        find.text(expectedTitle),
        findsWidgets,
        reason: '${user.role} → $route',
      );
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }

    const client = AppUser(
      id: '1',
      email: 'a@a.com',
      role: UserRole.client,
      firstName: 'Ana',
      lastName: 'P',
    );
    const reception = AppUser(
      id: '2',
      email: 'r@r.com',
      role: UserRole.reception,
      firstName: 'Rita',
      lastName: 'R',
    );

    await tryOpen(client, Routes.payments, 'Hola, Ana');
    await tryOpen(client, Routes.plans, 'Hola, Ana');
    await tryOpen(reception, Routes.plans, 'Hola, Rita');
    await tryOpen(reception, Routes.payments, 'Pagos en caja');
  });
}
