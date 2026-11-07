import 'dart:convert';
import 'dart:io' show InternetAddress;
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../core/config.dart';
import '../services/api_service.dart';
import '../services/tracking_service.dart';

class User {
  final String id, name, email;
  User({required this.id, required this.name, required this.email});
  factory User.fromJson(Map<String, dynamic> j) => User(
        id: (j['id'] ?? j['_id']).toString(),
        name: j['name'].toString(),
        email: j['email'].toString(),
      );
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email};
}

class AuthProvider extends ChangeNotifier {
  final _storage = const FlutterSecureStorage();
  User? user;
  bool isBootstrapping = true;
  bool startupOffline = false;

  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _cacheUser(User u) async {
    try {
      await _storage.write(key: 'cachedUser', value: jsonEncode(u.toJson()));
    } catch (_) {}
  }

  Future<User?> _cachedUser() async {
    final raw = await _read('cachedUser');
    if (raw == null) return null;
    try {
      return User.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return null;
    }
  }

  Future<void> _clearLocal() async {
    for (final k in ['accessToken', 'refreshToken', 'cachedUser']) {
      try {
        await _storage.delete(key: k);
      } catch (_) {}
    }
    user = null;
  }

  /// Restores the saved session. The user is signed out ONLY when the server rejects the
  /// refresh token. No internet, timeouts and server cold starts keep the session.
  Future<void> bootstrap() async {
    try {
      final refresh = await _read('refreshToken');
      final access = await _read('accessToken');
      if (refresh == null && access == null) return;

      // No internet at app start: keep the session, show only the offline screen.
      if (!await _hasInternet()) {
        user = await _cachedUser();
        startupOffline = true;
        return;
      }

      // Go straight to the app with the saved user, then verify in the background.
      user = await _cachedUser();
      if (user != null) {
        isBootstrapping = false;
        notifyListeners();
      }

      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          final fresh = await _loadProfile();
          user = fresh;
          startupOffline = false;
          await _cacheUser(fresh);
          break;
        } on ApiException catch (e) {
          if (e.statusCode == 0) {
            // Server unreachable: keep the session and show the offline screen.
            startupOffline = true;
            isBootstrapping = false;
            notifyListeners();
            break;
          }
          if (e.statusCode == 401 || e.statusCode == 403) {
            // ApiService already removed the tokens if the server rejected them.
            if (await _read('refreshToken') == null) await _clearLocal();
            break;
          }
        } catch (_) {}
        await Future.delayed(const Duration(seconds: 3));
      }
    } finally {
      isBootstrapping = false;
      notifyListeners();
    }
  }

  Future<bool> _hasInternet() async {
    if (kIsWeb) return true;
    try {
      final host = Uri.parse(AppConfig.apiBaseUrl).host;
      final r = await InternetAddress.lookup(host).timeout(const Duration(seconds: 6));
      return r.isNotEmpty && r.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Called by the Retry button on the offline screen.
  Future<void> retryStartup() async {
    startupOffline = false;
    isBootstrapping = true;
    notifyListeners();
    await bootstrap();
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

  static const googleCancelled = '__google_cancelled__';
  static const _googleWebClientId = '781184214923-qt2j1n3ab3i2lbujnfg4e6rr7mcr86lq.apps.googleusercontent.com';
  static bool _googleReady = false;

  /// Google sign-in with the phone's own account chooser (no browser), then Firebase,
  /// then the FamSafe server. Returns null on success, googleCancelled if the user closed
  /// the chooser, otherwise an error message.
  Future<String?> loginWithGoogle() async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      final gs = GoogleSignIn.instance;
      if (!_googleReady) {
        await gs.initialize(serverClientId: _googleWebClientId);
        _googleReady = true;
      }
      try {
        await gs.signOut();
      } catch (_) {}
      final account = await gs.authenticate();
      final googleToken = account.authentication.idToken;
      if (googleToken == null) return 'Google sign-in failed. Please try again.';
      final auth = fb.FirebaseAuth.instance;
      final cred = await auth.signInWithCredential(fb.GoogleAuthProvider.credential(idToken: googleToken));
      final idToken = await cred.user?.getIdToken();
      if (idToken == null) return 'Google sign-in failed. Please try again.';
      final res = await ApiService.instance.post('/api/auth/google', data: {'idToken': idToken});
      await _saveSession(res);
      try {
        await auth.signOut();
      } catch (_) {}
      try {
        await gs.signOut();
      } catch (_) {}
      return null;
    } on GoogleSignInException catch (e) {
      if (e.code.name == 'canceled') return googleCancelled;
      return 'Google sign-in failed (${e.code.name}). Please try again.';
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'network-request-failed') return 'No internet connection. Please try again.';
      return 'Google sign-in failed (${e.code}). Please try again.';
    } on ApiException catch (e) {
      try {
        await fb.FirebaseAuth.instance.signOut();
      } catch (_) {}
      return e.message;
    } catch (_) {
      return 'Something went wrong. Please try again.';
    }
  }

  Future<void> _saveSession(Map<String, dynamic> res) async {
    await _storage.write(key: 'accessToken', value: res['accessToken'] as String);
    await _storage.write(key: 'refreshToken', value: res['refreshToken'] as String);
    user = User.fromJson(Map<String, dynamic>.from(res['user']));
    await _cacheUser(user!);
    notifyListeners();
  }

  void applyName(String name) {
    final u = user;
    if (u == null) return;
    user = User(id: u.id, name: name, email: u.email);
    _cacheUser(user!);
    notifyListeners();
  }

  Future<void> saveTokens(String access, String refresh) async {
    await _storage.write(key: 'accessToken', value: access);
    await _storage.write(key: 'refreshToken', value: refresh);
  }

  /// The only action that ends the session on purpose.
  Future<void> logout() async {
    TrackingService.instance.stop();
    try {
      await ApiService.instance.post('/api/auth/logout');
    } catch (_) {}
    await _clearLocal();
    notifyListeners();
  }
}