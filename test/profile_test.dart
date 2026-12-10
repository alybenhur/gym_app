import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/app.dart';
import 'package:gym_app/features/auth/data/auth_repository.dart';
import 'package:gym_app/features/auth/domain/app_user.dart';
import 'package:gym_app/features/profile/data/profile_repository.dart';
import 'package:gym_app/features/profile/domain/physical_profile.dart';
import 'package:gym_app/features/routines/data/routines_repository.dart';

import 'app_flow_test.dart' show FakeAuthRepository;
import 'routines_test.dart' show FakeRoutinesRepository;

const client = AppUser(
  id: 'c1',
  email: 'ana@correo.com',
  role: UserRole.client,
  firstName: 'Ana',
  lastName: 'Pérez',
);

class FakeProfileRepository extends ProfileRepository {
  FakeProfileRepository() : super(Dio());

  Map<String, dynamic>? sent;

  @override
  Future<AppUser> save(PhysicalProfile profile) async {
    sent = profile.toJson();
    return AppUser(
      id: client.id,
      email: client.email,
      role: client.role,
      firstName: client.firstName,
      lastName: client.lastName,
      profile: PhysicalProfile.fromJson(sent),
    );
  }
}

void main() {
  group('PhysicalProfile', () {
    const full = {
      'birthDate': '1995-06-15T12:00:00.000Z',
      'sex': 'F',
      'weightKg': 62.5,
      'heightCm': 165,
      'level': 'BEGINNER',
      'goal': 'HYPERTROPHY',
      'injuries': ['KNEE'],
      'daysPerWeek': 3,
      'minutesPerSession': 60,
    };

    test('lee el JSON del servidor y lo devuelve en el formato del PATCH', () {
      final p = PhysicalProfile.fromJson(full);
      expect(p.isComplete, isTrue);
      expect(p.birthDate, DateTime(1995, 6, 15));
      expect(p.toJson(), {...full, 'birthDate': '1995-06-15'});
    });

    test(
      'incompleto si falta un dato obligatorio; las lesiones son opcionales',
      () {
        expect(
          PhysicalProfile.fromJson({...full, 'injuries': []}).isComplete,
          isTrue,
        );
        expect(
          PhysicalProfile.fromJson({...full}..remove('goal')).isComplete,
          isFalse,
        );
        expect(const PhysicalProfile().isComplete, isFalse);
      },
    );

    test('edad según el cumpleaños e IMC', () {
      final p = PhysicalProfile(
        birthDate: DateTime(1995, 6, 15),
        weightKg: 62.5,
        heightCm: 165,
      );
      expect(p.ageOn(DateTime(2026, 6, 14)), 30);
      expect(p.ageOn(DateTime(2026, 6, 15)), 31);
      expect(p.bmi, closeTo(22.96, 0.01));
    });
  });

  testWidgets('el cliente completa su perfil desde Mis rutinas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final profiles = FakeProfileRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository()..saved = client,
          ),
          profileRepositoryProvider.overrideWithValue(profiles),
          routinesRepositoryProvider.overrideWithValue(
            FakeRoutinesRepository(),
          ),
        ],
        child: const GymApp(),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    FilledButton next() => tester.widget<FilledButton>(
      find.ancestor(
        of: find.textContaining(RegExp(r'^(Siguiente|Guardar perfil)$')),
        matching: find.byType(FilledButton),
      ),
    );

    await tap(find.text('Mis rutinas'));
    expect(find.text('Antes de armar tu rutina'), findsOneWidget);
    await tap(find.text('Completar mi perfil'));

    // 1. Sobre ti
    expect(find.text('PASO 1 DE 6'), findsOneWidget);
    expect(next().onPressed, isNull);
    await tap(find.byKey(const Key('profile.birthDate')));
    await tap(find.text('ACEPTAR'));
    await tap(find.text('Mujer'));
    await tap(find.text('Siguiente'));

    // 2. Medidas
    await tester.enterText(find.byKey(const Key('profile.weight')), '62,5');
    await tester.enterText(find.byKey(const Key('profile.height')), '99');
    await tester.pump();
    expect(find.text('Entre 100 y 250 cm'), findsOneWidget);
    expect(next().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('profile.height')), '165');
    await tester.pump();
    expect(find.textContaining('23,0'), findsOneWidget);
    await tap(find.text('Siguiente'));

    // 3. Experiencia, 4. Objetivo
    await tap(find.byKey(const Key('profile.level.BEGINNER')));
    await tap(find.text('Siguiente'));
    await tap(find.byKey(const Key('profile.goal.HYPERTROPHY')));
    await tap(find.text('Siguiente'));

    // 5. Lesiones
    await tap(find.text('Rodilla'));
    await tap(find.text('Siguiente'));

    // 6. Disponibilidad
    expect(find.text('PASO 6 DE 6'), findsOneWidget);
    await tap(find.byKey(const Key('profile.days.3')));
    await tap(find.byKey(const Key('profile.minutes.60')));
    await tap(find.text('Guardar perfil'));

    expect(profiles.sent, {
      'birthDate': isA<String>(),
      'sex': 'F',
      'weightKg': 62.5,
      'heightCm': 165,
      'level': 'BEGINNER',
      'goal': 'HYPERTROPHY',
      'injuries': ['KNEE'],
      'daysPerWeek': 3,
      'minutesPerSession': 60,
    });
    // De vuelta en Mis rutinas, con el resumen del perfil y sin rutinas aún.
    expect(find.text('Tu perfil'), findsOneWidget);
    expect(find.textContaining('Ganar músculo'), findsOneWidget);
    expect(find.textContaining('Cuidado: Rodilla'), findsOneWidget);
    expect(find.text('Arma tu primera rutina'), findsOneWidget);
  });
}
