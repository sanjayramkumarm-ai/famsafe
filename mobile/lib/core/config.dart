import 'package:flutter/foundation.dart' show kIsWeb;

class AppConfig {
  // Chrome uses localhost; a phone uses your PC's Wi-Fi IPv4.
  static const String apiBaseUrl =
      kIsWeb ? 'http://localhost:4000' : 'http://127.0.0.1:4000';
}