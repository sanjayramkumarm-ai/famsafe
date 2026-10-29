import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../core/config.dart';

class ApiService {
  ApiService._();
  static final ApiService instance = ApiService._();

final _storage = const FlutterSecureStorage();
  late final Dio dio = _build();

Dio _build() {
    final d = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl, validateStatus: (_) => true));
    d.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _storage.read(key: 'accessToken');
        if (token != null) options.headers['Authorization'] = 'Bearer $token';
        handler.next(options);
      },
      onError: (e, handler) async {
        if (e.response?.statusCode == 401 && e.requestOptions.path != '/api/auth/refresh') {
          final refreshed = await refreshToken();
          if (refreshed) {
            final token = await _storage.read(key: 'accessToken');
            e.requestOptions.headers['Authorization'] = 'Bearer $token';
            return handler.resolve(await dio.fetch(e.requestOptions));
          }
        }
        handler.next(e);
      },
    ));
    return d;
  }

Future<bool> refreshToken() async {
    final refresh = await _storage.read(key: 'refreshToken');
    if (refresh == null) return false;
    try {
      final res = await Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl))
          .post('/api/auth/refresh', data: {'refreshToken': refresh});
      if (res.statusCode == 200) {
        await _storage.write(key: 'accessToken', res.data['accessToken']);
        return true;
      }
    } catch (_) {}
    await _storage.delete(key: 'accessToken');
    await _storage.delete(key: 'refreshToken');
    return false;
  }

Future<Map<String, dynamic>> post(String path, {Object? data}) async =>
      _json(await dio.post(path, data: data));

Future<Map<String, dynamic>> get(String path) async => _json(await dio.get(path));

Future<Map<String, dynamic>> patch(String path, {Object? data}) async =>
      _json(await dio.patch(path, data: data));

Future<Map<String, dynamic>> delete(String path) async => _json(await dio.delete(path));

Map<String, dynamic> _json(Response res) {
    final body = res.data is Map ? Map<String, dynamic>.from(res.data) : <String, dynamic>{};
    if (res.statusCode! >= 400) throw ApiException(res.statusCode!, body['error'] ?? 'Request failed');
    return body;
  }
}

class ApiException implements Exception {
  final int statusCode;
  final String message;
  ApiException(this.statusCode, this.message);
  @override
  String toString() => message;
}
