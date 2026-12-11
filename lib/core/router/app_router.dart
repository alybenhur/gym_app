import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/domain/app_user.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/auth/presentation/register_page.dart';
import '../../features/auth/presentation/splash_page.dart';
import '../../features/check_in/presentation/manual_check_in_page.dart';
import '../../features/check_in/presentation/my_qr_page.dart';
import '../../features/check_in/presentation/scan_page.dart';
import '../../features/check_in/presentation/today_check_ins_page.dart';
import '../../features/exercises/domain/exercise_models.dart';
import '../../features/exercises/presentation/catalog_page.dart';
import '../../features/exercises/presentation/exercise_detail_page.dart';
import '../../features/exercises/presentation/exercise_list_page.dart';
import '../../features/home/presentation/home_page.dart';
import '../../features/clients/presentation/client_detail_page.dart';
import '../../features/clients/presentation/clients_page.dart';
import '../../features/payments/presentation/cash_desk_page.dart';
import '../../features/payments/presentation/my_membership_page.dart';
import '../../features/payments/presentation/new_payment_page.dart';
import '../../features/payments/presentation/plans_admin_page.dart';
import '../../features/profile/presentation/profile_wizard_page.dart';
import '../../features/routines/presentation/my_routines_page.dart';
import '../../features/routines/presentation/routine_detail_page.dart';
import '../../features/routines/presentation/routine_editor_page.dart';
import '../../features/workout/presentation/progress_page.dart';
import '../../features/workout/presentation/workout_page.dart';
import '../../shared/widgets/client_backdrop.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';
  static const home = '/home';
  static const myQr = '/qr';
  static const membership = '/membership';
  static const scan = '/scan';
  static const manualCheckIn = '/scan/manual';
  static const todayCheckIns = '/check-ins';
  static const payments = '/payments';
  static const newPayment = '/payments/new';
  static const plans = '/plans';
  static const clients = '/clients';
  static const exercises = '/exercises';
  static const routines = '/routines';
  static const newRoutine = '/routines/new';
  static String routine(String id) => '/routines/$id';
  static String editRoutine(String id) => '/routines/$id/edit';
  static String workout(String id) => '/routines/$id/workout';
  static const profile = '/profile';
  static const progress = '/progress';

  /// Rutas solo para recepción y administración.
  static const staffOnly = [scan, todayCheckIns, payments, clients];

  /// Rutas solo para el administrador.
  static const adminOnly = [plans];
}

final routerProvider = Provider<GoRouter>((ref) {
  // Avisa al router cada vez que cambia la sesión para recalcular la redirección.
  final authChanges = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, _) => authChanges.value++);
  ref.onDispose(authChanges.dispose);

  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: authChanges,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final location = state.matchedLocation;

      // Arranque (restaurando sesión) o sin red al arrancar: pantalla de inicio.
      if (!auth.hasValue || auth.isLoading) {
        return location == Routes.splash ? null : Routes.splash;
      }

      final user = auth.value;
      final atAuthPage =
          location == Routes.login || location == Routes.register;
      if (user == null) return atAuthPage ? null : Routes.login;
      if (atAuthPage || location == Routes.splash) return Routes.home;
      if (Routes.staffOnly.any(location.startsWith) && !user.isStaff) {
        return Routes.home;
      }
      if (Routes.adminOnly.any(location.startsWith) &&
          user.role != UserRole.admin) {
        return Routes.home;
      }
      return null;
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashPage()),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginPage()),
      GoRoute(path: Routes.register, builder: (_, _) => const RegisterPage()),
      // Pantallas del cliente: llevan el fondo de la marca (ClientBackdrop).
      GoRoute(
        path: Routes.home,
        builder: (_, _) => const ClientBackdrop(child: HomePage()),
      ),
      GoRoute(
        path: Routes.routines,
        builder: (_, _) => const ClientBackdrop(child: MyRoutinesPage()),
        routes: [
          // "new" va antes de ":id" para que no se tome como un id.
          GoRoute(
            path: 'new',
            builder: (_, _) => const ClientBackdrop(child: RoutineEditorPage()),
          ),
          GoRoute(
            path: ':id',
            builder: (_, state) => ClientBackdrop(
              child: RoutineDetailPage(routineId: state.pathParameters['id']!),
            ),
            routes: [
              // Modo entrenamiento: fondo negro liso para concentrarse.
              GoRoute(
                path: 'workout',
                builder: (_, state) =>
                    WorkoutPage(routineId: state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'edit',
                builder: (_, state) => ClientBackdrop(
                  child: RoutineEditorPage(
                    routineId: state.pathParameters['id']!,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.progress,
        builder: (_, _) => const ClientBackdrop(child: ProgressPage()),
      ),
      GoRoute(
        path: Routes.profile,
        builder: (_, _) => const ClientBackdrop(child: ProfileWizardPage()),
      ),
      GoRoute(
        path: Routes.myQr,
        builder: (_, _) => const ClientBackdrop(child: MyQrPage()),
      ),
      GoRoute(
        path: Routes.membership,
        builder: (_, _) => const ClientBackdrop(child: MyMembershipPage()),
      ),
      GoRoute(
        path: Routes.scan,
        builder: (_, _) => const ScanPage(),
        routes: [
          GoRoute(path: 'manual', builder: (_, _) => const ManualCheckInPage()),
        ],
      ),
      GoRoute(
        path: Routes.todayCheckIns,
        builder: (_, _) => const TodayCheckInsPage(),
      ),
      GoRoute(
        path: Routes.payments,
        builder: (_, _) => const CashDeskPage(),
        routes: [
          GoRoute(
            path: 'new',
            builder: (_, state) =>
                NewPaymentPage(initialClient: state.extra as AppUser?),
          ),
        ],
      ),
      GoRoute(path: Routes.plans, builder: (_, _) => const PlansAdminPage()),
      GoRoute(
        path: Routes.clients,
        builder: (_, _) => const ClientsPage(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) =>
                ClientDetailPage(userId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: Routes.exercises,
        builder: (_, _) => const ClientBackdrop(child: CatalogPage()),
        routes: [
          GoRoute(
            path: 'group/:group',
            builder: (_, state) => ClientBackdrop(
              child: ExerciseListPage(
                group:
                    MuscleGroup.parse(state.pathParameters['group']) ??
                    MuscleGroup.chest,
              ),
            ),
          ),
          GoRoute(
            path: ':id',
            builder: (_, state) => ClientBackdrop(
              child: ExerciseDetailPage(
                exerciseId: state.pathParameters['id']!,
              ),
            ),
          ),
        ],
      ),
    ],
  );
});
