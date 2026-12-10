import 'dart:async';

import 'package:gym_app/core/theme/app_theme.dart';

/// Se ejecuta antes de cada archivo de pruebas.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Las pruebas no deben descargar la letra de la marca desde internet.
  AppTheme.brandFonts = false;
  await testMain();
}
