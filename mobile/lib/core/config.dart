import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;

class AppConfig {
  static const String _prod = 'https://famsafe-feaf.onrender.com';

  // Debug builds use your PC through adb reverse (or localhost in Chrome).
  // Release builds use the deployed server.
  // Override any time: flutter run --dart-define=API_URL=https://...
  static const String _override = String.fromEnvironment('API_URL');

  static String get apiBaseUrl {
    if (_override.isNotEmpty) return _override;
    if (kReleaseMode) return _prod;
    return kIsWeb ? 'http://localhost:4000' : 'http://127.0.0.1:4000';
  }
}