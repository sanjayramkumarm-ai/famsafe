import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ThemeProvider extends ChangeNotifier {
  static const _key = 'themeMode';
  final _storage = const FlutterSecureStorage();
  ThemeMode mode = ThemeMode.dark;

  Future<void> load() async {
    try {
      final v = await _storage.read(key: _key);
      if (v == 'light') mode = ThemeMode.light;
      if (v == 'dark') mode = ThemeMode.dark;
      if (v == 'system') mode = ThemeMode.system;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setMode(ThemeMode m) async {
    mode = m;
    notifyListeners();
    try {
      await _storage.write(key: _key, value: m.name);
    } catch (_) {}
  }
}