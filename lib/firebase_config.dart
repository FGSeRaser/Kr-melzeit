// Zugangsdaten für die Mama-&-Papa-Verbindung (Google Firebase).
// Von FGSeRaser · https://github.com/FGSeRaser
//
// Zu finden in der Firebase-Konsole → Projekteinstellungen → Allgemein:
//   apiKey    = „Web-API-Schlüssel“
//   projectId = „Projekt-ID“
// Sind beide leer, zeigt die App die Verbindung als „noch nicht eingerichtet“ an.
//
// Alternativ beim Bauen übergeben:
//   flutter build apk --dart-define=FB_API_KEY=... --dart-define=FB_PROJECT_ID=...

class FirebaseConfig {
  static const String apiKey = String.fromEnvironment('FB_API_KEY',
      defaultValue: 'AIzaSyDFV6iTuftiCPVWMAvqkoC3RrgffManpNo');
  static const String projectId =
      String.fromEnvironment('FB_PROJECT_ID', defaultValue: 'kruemelzeit');

  static bool get isSet => apiKey.isNotEmpty && projectId.isNotEmpty;
}
