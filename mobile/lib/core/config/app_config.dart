/// Configuration de l'application mobile.
///
/// L'adresse de l'API se change à la compilation, sans modifier le code :
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000
/// Par défaut : 10.0.2.2 = "localhost de votre PC" vu depuis l'émulateur Android.
class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  /// Préfixe des routes de l'API (versionnées).
  static const String apiPrefix = '/api/v1';

  static String get apiUrl => '$apiBaseUrl$apiPrefix';
}
