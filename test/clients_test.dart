import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/core/theme/app_theme.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/auth/domain/app_user.dart';
import 'package:gym_app/features/check_in/domain/check_in_models.dart';
import 'package:gym_app/features/clients/data/clients_repository.dart';
import 'package:gym_app/features/clients/presentation/client_detail_page.dart';
import 'package:gym_app/features/clients/presentation/clients_page.dart';
import 'package:gym_app/features/payments/domain/payment_models.dart';

import 'app_flow_test.dart' show FakeAuthRepository;

const admin = AppUser(
  id: 'a1',
  email: 'admin@gym.local',
  role: UserRole.admin,
  firstName: 'Admin',
  lastName: 'Gym',
);
const reception = AppUser(
  id: 'r1',
  email: 'rita@gym.local',
  role: UserRole.reception,
  firstName: 'Rita',
  lastName: 'Recepción',
);

final pedro = AppUser(
  id: 'c1',
  email: 'pedro@correo.com',
  role: UserRole.client,
  firstName: 'Pedro',
  lastName: 'Gómez',
  phone: '3001112233',
  membership: Membership(
    accessUntil: DateTime.now().add(const Duration(days: 10)),
    currentPlanType: 'MONTHLY',
  ),
);
const luisa = AppUser(
  id: 'c2',
  email: 'luisa@correo.com',
  role: UserRole.client,
  firstName: 'Luisa',
  lastName: 'Mora',
);

class FakeClientsRepository extends ClientsRepository {
  FakeClientsRepository() : super(Dio());

  final filters = <ClientFilter>[];
  AppUser current = luisa;
  final updates = <Map<String, Object?>>[];

  @override
  Future<ClientPage> list({
    String query = '',
    ClientFilter filter = ClientFilter.all,
  }) async {
    filters.add(filter);
    final items = switch (filter) {
      ClientFilter.active => [pedro],
      ClientFilter.none => [luisa],
      _ => [pedro, luisa],
    };
    return ClientPage(items, items.length);
  }

  @override
  Future<AppUser> get(String id) async => current;

  @override
  Future<List<PaymentRecord>> payments(String id) async => [
    PaymentRecord(
      id: 'p1',
      amount: 100000,
      method: PaymentMethod.cash,
      planName: 'Mensualidad',
      planType: PlanType.monthly,
      createdAt: DateTime(2026, 12, 9, 22, 5),
    ),
  ];

  @override
  Future<List<CheckInEntry>> checkIns(String id) async => [
    CheckInEntry(
      id: 'k1',
      checkedInAt: DateTime(2026, 12, 9, 21, 42),
      isManual: false,
      source: CheckInSource.trial,
    ),
  ];

  @override
  Future<AppUser> update(String id, {UserRole? role, bool? blocked}) async {
    updates.add({'id': id, 'role': role, 'blocked': blocked});
    current = AppUser(
      id: current.id,
      email: current.email,
      role: role ?? current.role,
      firstName: current.firstName,
      lastName: current.lastName,
      blocked: blocked ?? current.blocked,
    );
    return current;
  }
}

Widget app(
  Widget child, {
  required AppUser me,
  required ClientsRepository repo,
}) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(FakeAuthRepository()..saved = me),
    clientsRepositoryProvider.overrideWithValue(repo),
  ],
  child: MaterialApp(
    theme: AppTheme.dark,
    locale: const Locale('es'),
    supportedLocales: const [Locale('es')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: child,
  ),
);

void main() {
  setUp(() {});

  testWidgets('la lista filtra por acceso', (tester) async {
    final repo = FakeClientsRepository();
    await tester.pumpWidget(app(const ClientsPage(), me: admin, repo: repo));
    await tester.pumpAndSettle();

    expect(find.text('Pedro Gómez'), findsOneWidget);
    expect(find.text('Luisa Mora'), findsOneWidget);
    expect(find.text('2 personas'), findsOneWidget);
    expect(find.text('Sin plan activo'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Sin plan'));
    await tester.pumpAndSettle();
    expect(repo.filters.last, ClientFilter.none);
    expect(find.text('Pedro Gómez'), findsNothing);
    expect(find.text('1 persona'), findsOneWidget);
  });

  testWidgets('el filtro Personal solo lo ve el administrador', (tester) async {
    await tester.pumpWidget(
      app(const ClientsPage(), me: reception, repo: FakeClientsRepository()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Personal'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      app(const ClientsPage(), me: admin, repo: FakeClientsRepository()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Personal'), findsOneWidget);
  });

  testWidgets('el administrador bloquea y cambia el rol desde la ficha', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = FakeClientsRepository();
    await tester.pumpWidget(
      app(
        const ClientDetailPage(userId: 'c2'),
        me: admin,
        repo: repo,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Luisa Mora'), findsOneWidget);
    expect(find.text('Sin plan activo'), findsOneWidget);
    expect(find.text('Mensualidad'), findsOneWidget); // historial de pagos

    await tester.tap(find.text('Bloquear cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('¿Bloquear la cuenta?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Bloquear'));
    await tester.pumpAndSettle();
    expect(repo.updates.last, {'id': 'c2', 'role': null, 'blocked': true});
    expect(find.text('Activar cuenta'), findsOneWidget);
    // Con la cuenta bloqueada no se puede cobrar ni registrar ingreso.
    final cobrar = find.ancestor(
      of: find.text('Cobrar'),
      matching: find.byWidgetPredicate((w) => w is FilledButton),
    );
    expect(tester.widget<FilledButton>(cobrar).onPressed, isNull);

    await tester.tap(find.text('Cambiar rol'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recepción'));
    await tester.pumpAndSettle();
    expect(repo.updates.last, {
      'id': 'c2',
      'role': UserRole.reception,
      'blocked': null,
    });
  });

  testWidgets('recepción ve la ficha sin opciones de administración', (
    tester,
  ) async {
    final repo = FakeClientsRepository()..current = pedro;
    await tester.pumpWidget(
      app(
        const ClientDetailPage(userId: 'c1'),
        me: reception,
        repo: repo,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pedro Gómez'), findsOneWidget);
    expect(find.textContaining('Activa hasta el'), findsOneWidget);
    expect(find.text('Cobrar'), findsOneWidget);
    expect(find.text('Cambiar rol'), findsNothing);
    expect(find.text('Bloquear cuenta'), findsNothing);
  });

  testWidgets('el administrador no puede modificarse a sí mismo', (
    tester,
  ) async {
    final repo = FakeClientsRepository()..current = admin;
    await tester.pumpWidget(
      app(
        const ClientDetailPage(userId: 'a1'),
        me: admin,
        repo: repo,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Admin Gym'), findsOneWidget);
    expect(find.text('Cambiar rol'), findsNothing);
  });
}
