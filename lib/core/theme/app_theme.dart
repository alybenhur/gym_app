import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Identidad visual de Master's Gym: fondo negro, texto blanco, rojo de la marca
/// para acciones y verde (el puño del logo) para estados positivos.
abstract final class AppColors {
  /// Rojo del texto "GYM" del logo.
  static const red = Color(0xFFD9272E);
  static const redDark = Color(0xFF5A1014);
  static const black = Color(0xFF0B0C0E);
  static const charcoal = Color(0xFF1F2328);
  static const white = Colors.white;
  static const grey = Color(0xFFA9AEB6);

  /// Verde del puño del logo.
  static const green = Color(0xFF5FAB4A);

  /// Solo para estados: membresía activa, ingreso permitido, pago registrado.
  static const success = Color(0xFF6CC24A);
  static const warning = Color(0xFFF4A261);
}

class AppTheme {
  /// Letra condensada de la marca en títulos. Las pruebas la desactivan para no
  /// descargar fuentes (ver test/flutter_test_config.dart).
  static bool brandFonts = true;

  static TextTheme _textTheme(TextTheme base) {
    if (!brandFonts) return base;
    TextStyle? condensed(TextStyle? s) => s == null
        ? null
        : GoogleFonts.barlowCondensed(
            textStyle: s,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          );
    return base.copyWith(
      displayLarge: condensed(base.displayLarge),
      displayMedium: condensed(base.displayMedium),
      displaySmall: condensed(base.displaySmall),
      headlineLarge: condensed(base.headlineLarge),
      headlineMedium: condensed(base.headlineMedium),
      headlineSmall: condensed(base.headlineSmall),
      titleLarge: condensed(base.titleLarge),
    );
  }

  static const _scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AppColors.red,
    onPrimary: AppColors.white,
    primaryContainer: AppColors.redDark,
    onPrimaryContainer: AppColors.white,
    secondary: AppColors.white,
    onSecondary: AppColors.black,
    secondaryContainer: Color(0xFF26292F),
    onSecondaryContainer: AppColors.white,
    tertiary: AppColors.red,
    onTertiary: AppColors.white,
    error: Color(0xFFFF6B6B),
    onError: AppColors.black,
    errorContainer: Color(0xFF3D1418),
    onErrorContainer: Color(0xFFFFB4B9),
    surface: AppColors.black,
    onSurface: AppColors.white,
    onSurfaceVariant: AppColors.grey,
    surfaceContainerLowest: Color(0xFF060708),
    surfaceContainerLow: Color(0xFF141518),
    surfaceContainer: Color(0xFF181A1D),
    surfaceContainerHigh: Color(0xFF1F2227),
    surfaceContainerHighest: Color(0xFF292C32),
    outline: Color(0xFF4A4E55),
    outlineVariant: Color(0xFF33363C),
    inverseSurface: AppColors.white,
    onInverseSurface: AppColors.black,
    inversePrimary: AppColors.redDark,
    shadow: Colors.black,
    scrim: Colors.black,
    surfaceTint: Colors.transparent,
  );

  static ThemeData get dark {
    const scheme = _scheme;
    final radius = BorderRadius.circular(12);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: color, width: width),
        );

    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    final text = _textTheme(base.textTheme);

    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      textTheme: text,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.black,
        foregroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: text.titleLarge?.copyWith(
          fontSize: 24,
          color: AppColors.white,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        labelStyle: const TextStyle(color: AppColors.grey),
        floatingLabelStyle: const TextStyle(color: AppColors.red),
        prefixIconColor: AppColors.grey,
        suffixIconColor: AppColors.grey,
        border: border(Colors.transparent),
        enabledBorder: border(Colors.transparent),
        focusedBorder: border(AppColors.red, 2),
        errorBorder: border(scheme.error),
        focusedErrorBorder: border(scheme.error, 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.red,
          foregroundColor: AppColors.white,
          disabledBackgroundColor: AppColors.redDark,
          disabledForegroundColor: AppColors.grey,
          // Alto cómodo para tocar; el ancho lo decide cada pantalla.
          minimumSize: const Size(64, 52),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.red),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        margin: EdgeInsets.zero,
      ),
      checkboxTheme: CheckboxThemeData(
        side: const BorderSide(color: AppColors.grey, width: 1.5),
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? AppColors.red : null,
        ),
        checkColor: const WidgetStatePropertyAll(AppColors.white),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.surfaceContainerHighest,
        contentTextStyle: const TextStyle(color: AppColors.white),
        behavior: SnackBarBehavior.floating,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.red,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.red,
        foregroundColor: AppColors.white,
      ),
    );
  }
}
