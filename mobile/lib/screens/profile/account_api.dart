import '../../services/api_service.dart';

class AccountApi {
  static String err(Object e) =>
      e is ApiException ? e.message : 'Could not reach the server. Check your connection and try again.';

  static Future<Map<String, dynamic>> profile() async {
    final r = await ApiService.instance.get('/api/account/profile');
    return r['profile'] is Map ? Map<String, dynamic>.from(r['profile']) : <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> update({String? name, String? phone}) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name;
    if (phone != null) body['phoneNumber'] = phone;
    final r = await ApiService.instance.patch('/api/account/profile', data: body);
    return r['profile'] is Map ? Map<String, dynamic>.from(r['profile']) : <String, dynamic>{};
  }

  /// Returns the new (access, refresh) tokens.
  static Future<(String, String)> changePassword(String current, String next) async {
    final r = await ApiService.instance.post('/api/account/password',
        data: {'currentPassword': current, 'newPassword': next});
    return ('${r['accessToken']}', '${r['refreshToken']}');
  }
}