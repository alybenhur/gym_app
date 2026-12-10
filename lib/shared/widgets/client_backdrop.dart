import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/auth_controller.dart';

/// Fondo de la marca (ladrillo, diagonales y logo en marca de agua) para las
/// pantallas que ve el cliente. Recepción y administración siguen con fondo negro.
///
/// Cada pantalla pinta su propio fondo, así que las transiciones entre páginas
/// no dejan ver la anterior.
class ClientBackdrop extends ConsumerWidget {
  const ClientBackdrop({super.key, required this.child});

  final Widget child;

  static const image = AssetImage('assets/brand/fondo_cliente.jpg');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    if (user == null || user.isStaff) return child;

    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xFF101114),
        image: DecorationImage(image: image, fit: BoxFit.cover),
      ),
      child: DecoratedBox(
        // Oscurece un poco el centro para que listas y textos se lean bien.
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            radius: 1.0,
            colors: [Color(0x8C000000), Color(0x33000000)],
          ),
        ),
        child: Theme(
          data: theme.copyWith(
            scaffoldBackgroundColor: Colors.transparent,
            appBarTheme: theme.appBarTheme.copyWith(
              backgroundColor: Colors.transparent,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
