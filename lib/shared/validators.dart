/// Validaciones de formularios, alineadas con las del backend.
abstract final class Validators {
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final _phone = RegExp(r'^\+?[0-9]{7,15}$');
  static final _letter = RegExp(r'[A-Za-z]');
  static final _digit = RegExp(r'\d');

  /// Quita espacios y guiones del teléfono antes de validarlo o enviarlo.
  static String cleanPhone(String value) =>
      value.replaceAll(RegExp(r'[\s-]'), '');

  static String? required(String? value, String field) =>
      (value == null || value.trim().isEmpty) ? 'Ingresa $field' : null;

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Ingresa tu correo';
    if (!_email.hasMatch(v)) return 'Correo no válido';
    return null;
  }

  static String? phone(String? value) {
    final v = cleanPhone(value ?? '');
    if (v.isEmpty) return 'Ingresa tu celular';
    if (!_phone.hasMatch(v)) return 'Celular no válido (7 a 15 dígitos)';
    return null;
  }

  static String? password(String? value) {
    final v = value ?? '';
    if (v.length < 8) return 'Mínimo 8 caracteres';
    if (v.length > 72) return 'Máximo 72 caracteres';
    if (!_letter.hasMatch(v) || !_digit.hasMatch(v)) {
      return 'Debe tener al menos una letra y un número';
    }
    return null;
  }
}
