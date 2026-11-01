import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../services/api_service.dart';

class User {
  final String id, name, email;
  User({required this.id, required this.name, required this.email});
  factory User.fromJson(Map<String, dynamic> j) => User(
        id: (j['id'] ?? j['_id']).toString(),
        name: j['name'].toString(),
        email: j['email'].toString(),
      );
}

class AuthProvider extends ChangeNotifier {
  final _storage = const FlutterSecureStorage();
  User? user;
  bool isBootstrapping = true;

  Future<void> bootstrap() async {
    final token = await _storage.read(key: 'accessToken');
    if (token != null) {
      try {
        user = await _loadProfile();
      } catch (_) {
        await logout();
      }
    }
    isBootstrapping = false;
    notifyListeners();
  }

  Future<User> _loadProfile() async {
    final res = await ApiService.instance.get('/api/auth/me');
    return User.fromJson(Map<String, dynamic>.from(res['user']));
  }

  Future<String?> register(String name, String email, String password) async {
    try {
      final res = await ApiService.instance.post('/api/auth/register',
          data: {'name': name, 'email': email, 'password': password});
      await _saveSession(res);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Something went wrong. Please try again.';
    }
  }

  Future<String?> login(String email, String password) async {
    try {
      final res = await ApiService.instance.post('/api/auth/login',
          data: {'email': email, 'password': password});
      await _saveSession(res);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Something went wrong. Please try again.';
    }
  }

  Future<void> _saveSession(Map<String, dynamic> res) async {
    await _storage.write(key: 'accessToken', value: res['accessToken'] as String);
    await _storage.write(key: 'refreshToken', value: res['refreshToken'] as String);
    user = User.fromJson(Map<String, dynamic>.from(res['user']));
    notifyListeners();
  }

  void applyName(String name) {
    final u = user;
    if (u == null) return;
    user = User(id: u.id, name: name, email: u.email);
    notifyListeners();
  }

  Future<void> saveTokens(String access, String refresh) async {
    await _storage.write(key: 'accessToken', value: access);
    await _storage.write(key: 'refreshToken', value: refresh);
  }

  Future<void> logout() async {
    try {
      await ApiService.instance.post('/api/auth/logout');
    } catch (_) {}
    await _storage.delete(key: 'accessToken');
    await _storage.delete(key: 'refreshToken');
    user = null;
    notifyListeners();
  }
}