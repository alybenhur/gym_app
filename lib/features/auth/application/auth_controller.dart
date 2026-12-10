import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_repository.dart';
import '../domain/app_user.dart';

/// Usuario con sesión iniciada, o null si no hay sesión.
/// Mientras carga por primera vez la app muestra la pantalla de inicio.
final authControllerProvider = AsyncNotifierProvider<AuthController, AppUser?>(
  AuthController.new,
  // Sin reintentos automáticos: si no hay red, el usuario decide cuándo reintentar.
  retry: (_, _) => null,
);

class AuthController extends AsyncNotifier<AppUser?> {
  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  Future<AppUser?> build() =>
      ref.watch(authRepositoryProvider).restoreSession();

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_repo.restoreSession);
  }

  /// Lanza [ApiException] si falla; la pantalla muestra el mensaje.
  Future<void> login(String email, String password) async {
    final user = await _repo.login(email: email, password: password);
    state = AsyncData(user);
  }

  Future<void> register(RegisterData data) async {
    final user = await _repo.register(data);
    state = AsyncData(user);
  }

  /// El servidor devolvió el usuario actualizado (por ejemplo, tras guardar el perfil).
  void setUser(AppUser user) {
    if (state.value != null) state = AsyncData(user);
  }

  /// Vuelve a leer el usuario del servidor (membresía actualizada).
  /// Si falla, se conserva lo que había.
  Future<void> refreshUser() async {
    if (state.value == null) return;
    try {
      state = AsyncData(await _repo.me());
    } catch (_) {}
  }

  Future<void> logout() async {
    await _repo.logout();
    state = const AsyncData(null);
  }

  /// La renovación del token falló: se vuelve al inicio de sesión.
  void onSessionExpired() {
    if (state.value != null) state = const AsyncData(null);
  }
}
