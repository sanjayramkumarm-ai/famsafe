import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

enum PinResult { ok, wrong, lockedOut }

/// App lock state. The PIN is never stored: only a salted hash is kept in secure storage.
class AppLock extends ChangeNotifier {
  AppLock._();
  static final AppLock instance = AppLock._();

  static const _s = FlutterSecureStorage();
  static const pinLength = 6;
  static const freeAttempts = 5;

  bool loaded = false;
  bool enabled = false;
  bool biometric = false;
  bool locked = false;
  bool authenticating = false;
  int timeoutSeconds = 60;
  int failed = 0;
  DateTime? lockedUntil;
  final LocalAuthentication _bio = LocalAuthentication();

  Future<String?> _r(String k) async {
    try {
      return await _s.read(key: k);
    } catch (_) {
      return null;
    }
  }

  Future<void> load() async {
    final hash = await _r('lock_hash');
    enabled = hash != null && hash.isNotEmpty && (await _r('lock_enabled')) == '1';
    biometric = enabled && (await _r('lock_bio')) == '1';
    timeoutSeconds = int.tryParse(await _r('lock_timeout') ?? '') ?? 60;
    failed = int.tryParse(await _r('lock_failed') ?? '') ?? 0;
    final until = int.tryParse(await _r('lock_until') ?? '');
    lockedUntil = until == null ? null : DateTime.fromMillisecondsSinceEpoch(until);
    locked = enabled; // a cold start always asks for the PIN
    loaded = true;
    notifyListeners();
  }

  String _hash(String pin, String salt) {
    List<int> b = utf8.encode('$salt:$pin');
    final s = utf8.encode(salt);
    for (var i = 0; i < 20000; i++) {
      b = sha256.convert([...b, ...s]).bytes;
    }
    return base64Encode(b);
  }

  bool _same(String a, String b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return d == 0;
  }

  int get lockoutSecondsLeft {
    final u = lockedUntil;
    if (u == null) return 0;
    final ms = u.difference(DateTime.now()).inMilliseconds;
    return ms > 0 ? (ms / 1000).ceil() : 0;
  }

  int get attemptsLeft => max(0, freeAttempts - failed);

  Future<void> _resetFailures() async {
    failed = 0;
    lockedUntil = null;
    try {
      await _s.write(key: 'lock_failed', value: '0');
      await _s.delete(key: 'lock_until');
    } catch (_) {}
  }

  Future<void> setPin(String pin) async {
    final r = Random.secure();
    final salt = base64Encode(List<int>.generate(16, (_) => r.nextInt(256)));
    await _s.write(key: 'lock_salt', value: salt);
    await _s.write(key: 'lock_hash', value: _hash(pin, salt));
    await _s.write(key: 'lock_enabled', value: '1');
    await _resetFailures();
    enabled = true;
    locked = false;
    notifyListeners();
  }

  Future<PinResult> verify(String pin) async {
    if (lockoutSecondsLeft > 0) return PinResult.lockedOut;
    final salt = await _r('lock_salt');
    final hash = await _r('lock_hash');
    if (salt == null || hash == null) return PinResult.wrong;
    if (_same(_hash(pin, salt), hash)) {
      await _resetFailures();
      return PinResult.ok;
    }
    failed++;
    try {
      await _s.write(key: 'lock_failed', value: '$failed');
    } catch (_) {}
    if (failed >= freeAttempts) {
      final secs = min(30 * pow(2, failed - freeAttempts).toInt(), 900);
      lockedUntil = DateTime.now().add(Duration(seconds: secs));
      try {
        await _s.write(key: 'lock_until', value: '${lockedUntil!.millisecondsSinceEpoch}');
      } catch (_) {}
      return PinResult.lockedOut;
    }
    return PinResult.wrong;
  }

  void unlock() {
    locked = false;
    notifyListeners();
  }

  void lockNow() {
    if (!enabled) return;
    locked = true;
    notifyListeners();
  }

  Future<void> setTimeout(int seconds) async {
    timeoutSeconds = seconds;
    await _s.write(key: 'lock_timeout', value: '$seconds');
    notifyListeners();
  }

  Future<void> setBiometric(bool v) async {
    biometric = v;
    await _s.write(key: 'lock_bio', value: v ? '1' : '0');
    notifyListeners();
  }

  /// Removes the PIN and every lock setting.
  Future<void> clearAll() async {
    for (final k in ['lock_enabled', 'lock_salt', 'lock_hash', 'lock_bio', 'lock_timeout', 'lock_failed', 'lock_until']) {
      try {
        await _s.delete(key: k);
      } catch (_) {}
    }
    enabled = false;
    biometric = false;
    locked = false;
    failed = 0;
    lockedUntil = null;
    timeoutSeconds = 60;
    notifyListeners();
  }

  /// Returns a label such as "Fingerprint", or null when biometrics are not available.
  Future<String?> biometricLabel() async {
    try {
      if (!await _bio.isDeviceSupported() || !await _bio.canCheckBiometrics) return null;
      final t = await _bio.getAvailableBiometrics();
      if (t.isEmpty) return null;
      final f = t.contains(BiometricType.fingerprint);
      final face = t.contains(BiometricType.face);
      if (f && face) return 'Fingerprint or face';
      if (f) return 'Fingerprint';
      if (face) return 'Face';
      return 'Biometrics';
    } catch (_) {
      return null;
    }
  }

  Future<bool> authenticateBiometric(String reason) async {
    authenticating = true;
    try {
      return await _bio.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
    } catch (_) {
      return false;
    } finally {
      // the system prompt pauses/resumes the app: ignore that for a moment
      Future.delayed(const Duration(milliseconds: 600), () => authenticating = false);
    }
  }
}