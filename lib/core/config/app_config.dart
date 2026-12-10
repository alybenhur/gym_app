import 'package:flutter/foundation.dart';

class AppConfig {
  static const appName = "Master's Gym";
  static const slogan = 'Entrena tu cuerpo, fortalece tu mente';

  /// Se puede fijar al compilar: --dart-define=API_URL=https://api.ejemplo.com/api
  static const _apiUrlOverride = String.fromEnvironment('API_URL');

  static String get apiUrl {
    if (_apiUrlOverride.isNotEmpty) return _apiUrlOverride;
    // El emulador de Android ve la máquina anfitriona en 10.0.2.2.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000/api';
    }
    return 'http://localhost:3000/api';
  }
}
