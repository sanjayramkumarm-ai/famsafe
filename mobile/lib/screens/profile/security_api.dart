import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../services/api_service.dart';

class SecurityApi {
  static const _s = FlutterSecureStorage();

  /// Signs out every other device. This phone receives new tokens and stays signed in.
  static Future<void> signOutOtherDevices() async {
    final r = await ApiService.instance.post('/api/account/sessions/revoke-others');
    final a = r['accessToken'];
    final b = r['refreshToken'];
    if (a is! String || b is! String) throw ApiException(0, 'Unexpected response from the server.');
    await _s.write(key: 'accessToken', value: a);
    await _s.write(key: 'refreshToken', value: b);
  }
}