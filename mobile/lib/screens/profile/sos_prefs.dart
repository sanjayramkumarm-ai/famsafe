import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// SOS preferences kept on this phone. The SOS screen can read these.
class SosPrefs {
  static const _s = FlutterSecureStorage();

  static const methodConfirm = 'confirm'; // tap, then countdown
  static const methodHold = 'hold'; // press and hold

  static Future<String> method() async {
    try {
      final v = await _s.read(key: 'sos_method');
      return v == methodHold ? methodHold : methodConfirm;
    } catch (_) {
      return methodConfirm;
    }
  }

  static Future<int> countdown() async {
    try {
      final v = int.tryParse(await _s.read(key: 'sos_countdown') ?? '');
      return (v == 3 || v == 5 || v == 10) ? v! : 5;
    } catch (_) {
      return 5;
    }
  }

  static Future<bool> sound() async {
    try {
      return (await _s.read(key: 'sos_sound')) != '0';
    } catch (_) {
      return true;
    }
  }

  static Future<void> setMethod(String v) => _s.write(key: 'sos_method', value: v);
  static Future<void> setCountdown(int v) => _s.write(key: 'sos_countdown', value: '$v');
  static Future<void> setSound(bool v) => _s.write(key: 'sos_sound', value: v ? '1' : '0');
}