/// Konfigurasi URL REST API Laravel KP-SPAMS Tirta Tama.
/// Dapat di-override saat build GitHub Actions via --dart-define=API_BASE_URL=https://domain.id
class ApiConfig {
  ApiConfig._();

  static const String defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://cater.belajaridn.com',
  );

  static String normalizeBaseUrl(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
    return trimmed.isEmpty ? defaultBaseUrl : trimmed;
  }
}
