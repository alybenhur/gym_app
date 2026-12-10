import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_exception.dart';
import '../application/auth_controller.dart';

/// Pantalla de bienvenida: imagen de la marca mientras se recupera la sesión.
class SplashPage extends ConsumerWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return Scaffold(
      body: DecoratedBox(
        // La imagen trae el logo y el lema; en pantallas más alargadas que 9:16
        // solo se recortan los costados, que no tienen texto.
        decoration: const BoxDecoration(
          color: Color(0xFF0B0C0E),
          image: DecorationImage(
            image: AssetImage('assets/brand/splash.jpg'),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
          ),
        ),
        child: Semantics(
          label: "${AppConfig.appName}. ${AppConfig.slogan}",
          child: SafeArea(
            child: Align(
              alignment: const Alignment(0, 0.72),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: auth.hasError && !auth.isLoading
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: Text(
                              ApiException.from(auth.error!).message,
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.tonal(
                            onPressed: () => ref
                                .read(authControllerProvider.notifier)
                                .retry(),
                            child: const Text('Reintentar'),
                          ),
                        ],
                      )
                    : const CircularProgressIndicator(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
