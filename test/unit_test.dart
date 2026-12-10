import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_app/core/network/api_exception.dart';
import 'package:gym_app/features/auth/domain/app_user.dart';
import 'package:gym_app/shared/validators.dart';

void main() {
  group('Validators', () {
    test('correo', () {
      expect(Validators.email(''), 'Ingresa tu correo');
      expect(Validators.email('ana@'), 'Correo no válido');
      expect(Validators.email(' ana@correo.com '), isNull);
    });

    test('celular acepta espacios y guiones, como el backend', () {
      expect(Validators.phone('300 123-4567'), isNull);
      expect(Validators.cleanPhone('300 123-4567'), '3001234567');
      expect(Validators.phone('+57 300 123 4567'), isNull);
      expect(Validators.phone('123'), isNotNull);
    });

    test('contraseña: 8+ caracteres con letra y número', () {
      expect(Validators.password('corta1'), 'Mínimo 8 caracteres');
      expect(Validators.password('solotexto'), isNotNull);
      expect(Validators.password('12345678'), isNotNull);
      expect(Validators.password('Clave1234'), isNull);
    });
  });

  group('ApiException', () {
    final request = RequestOptions(path: '/auth/register');

    test('usa code y message del backend', () {
      final e = ApiException.from(
        DioException(
          requestOptions: request,
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: request,
            statusCode: 409,
            data: {
              'code': 'EMAIL_IN_USE',
              'message': 'El correo ya está registrado',
            },
          ),
        ),
      );
      expect(e.code, 'EMAIL_IN_USE');
      expect(e.message, 'El correo ya está registrado');
      expect(e.statusCode, 409);
    });

    test('sin conexión da un mensaje claro', () {
      final e = ApiException.from(
        DioException(
          requestOptions: request,
          type: DioExceptionType.connectionError,
        ),
      );
      expect(e.isNetwork, isTrue);
      expect(e.message, contains('conectar'));
    });
  });

  group('AppUser.fromJson', () {
    test('lee rol y membresía', () {
      final user = AppUser.fromJson({
        'id': '1',
        'email': 'ana@correo.com',
        'role': 'RECEPTION',
        'firstName': 'Ana',
        'lastName': 'Pérez',
        'membership': {
          'accessUntil': DateTime.now()
              .add(const Duration(days: 3))
              .toIso8601String(),
          'currentPlanType': 'MONTHLY',
          'entriesAvailable': 0,
        },
      });
      expect(user.role, UserRole.reception);
      expect(user.isStaff, isTrue);
      expect(user.fullName, 'Ana Pérez');
      expect(user.membership.isActive, isTrue);
    });

    test('sin membresía queda inactiva', () {
      final user = AppUser.fromJson({
        'id': '2',
        'email': 'luis@correo.com',
        'role': 'CLIENT',
        'firstName': 'Luis',
        'lastName': 'Gómez',
      });
      expect(user.role, UserRole.client);
      expect(user.membership.isActive, isFalse);
    });
  });
}
