import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../services/api_service.dart';

class User {
  final String id, name, email;
  User({required this.id, required this.name, required this.email});
  factory User.fromJson(Map<String, dynamic> j) =>
      User(id: j['id'] ?? j['_id'], name: j['name'], email: j['email']);
}

class AuthProvider extends ChangeNotifier {
  final _storage = const FlutterSecureStorage();
  User? user;
  bool isBootstrapping = true;

Future<void> bootstrap() async {
    final token = await _storage.read(key: 'accessToken');
    if (token != null) {
      try {
        final res = await ApiService.instance.get('/api/families');
        user = await _loadProfile();
        if (res.containsKey('error')) throw '';
      } catch (_) {
        await logout();
      }
    }
    isBootstrapping = false;
    notifyListeners();
  }

Future<User> _loadProfile() async {
    final res = await ApiService.instance.get('/api/auth/me');
    return User.fromJson(res['user']);
  }

Future<String?> register(String name, String email, String password) async {
    try {
      final res = await ApiService.instance.post('/api/auth/register',
          data: {'name': name, 'email': email, 'password': password});
      await _saveSession(res);
      return null;
    } on ApiException catch (e) { return e.message; }
  }

Future<String?> login(String email, String password) async {
    try {
      final res = await ApiService.instance.post('/api/auth/login',
          data: {'email': email, 'password': password});
      await _saveSession(res);
      return null;
    } on ApiException catch (e) { return e.message; }
  }

Future<void> _saveSession(Map<String, dynamic> res) async {
    await _storage.write(key: 'accessToken', res['accessToken']);
    await _storage.write(key: 'refreshToken', res['refreshToken']);
    user = User.fromJson(res['user']);
    notifyListeners();
  }

Future<void> logout() async {
    try { await ApiService.instance.post('/api/auth/logout'); } catch (_) {}
    await _storage.delete(key: 'accessToken');
    await _storage.delete(key: 'refreshToken');
    user = null;
    notifyListeners();
  }
}
