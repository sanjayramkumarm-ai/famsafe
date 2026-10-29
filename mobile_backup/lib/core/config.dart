// Run with:
// flutter run --dart-define=API_BASE_URL=http://10.0.2.2:4000
// (10.0.2.2 = host machine from the Android emulator)
class AppConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:4000',
  );
  static const socketUrl = String.fromEnvironment(
    'SOCKET_URL',
    defaultValue: 'http://10.0.2.2:4000',
  );
  static const maxFamilyMembers = 7;
}
