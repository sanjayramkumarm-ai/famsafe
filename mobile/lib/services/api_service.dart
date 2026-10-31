import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../core/config.dart';

class ApiService {
  ApiService._();
  static final ApiService instance = ApiService._();

  final _storage = const FlutterSecureStorage();
  late final Dio dio = _build();

  Dio _build() {
    final d = Dio(BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      validateStatus: (_) => true,
    ));

    d.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _storage.read(key: 'accessToken');
        if (token != null) options.headers['Authorization'] = 'Bearer $token';
        handler.next(options);
      },
      onResponse: (response, handler) async {
        final req = response.requestOptions;
        final isAuthPath = req.path == '/api/auth/refresh' ||
            req.path == '/api/auth/login' ||
            req.path == '/api/auth/register';
        if (response.statusCode == 401 && !isAuthPath && req.extra['retried'] != true) {
          final refreshed = await refreshToken();
          if (refreshed) {
            final token = await _storage.read(key: 'accessToken');
            req.headers['Authorization'] = 'Bearer $token';
            req.extra['retried'] = true;
            try {
              return handler.resolve(await dio.fetch(req));
            } on DioException catch (e) {
              return handler.reject(e);
            }
          }
        }
        handler.next(response);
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
      if (res.statusCode == 200 && res.data['accessToken'] != null) {
        await _storage.write(key: 'accessToken', value: res.data['accessToken'] as String);
        if (res.data['refreshToken'] != null) {
          await _storage.write(key: 'refreshToken', value: res.data['refreshToken'] as String);
        }
        return true;
      }
    } catch (_) {}
    await _storage.delete(key: 'accessToken');
    await _storage.delete(key: 'refreshToken');
    return false;
  }

  Future<Map<String, dynamic>> post(String path, {Object? data}) =>
      _send(() => dio.post(path, data: data));

  Future<Map<String, dynamic>> get(String path) => _send(() => dio.get(path));

  Future<Map<String, dynamic>> patch(String path, {Object? data}) =>
      _send(() => dio.patch(path, data: data));

  Future<Map<String, dynamic>> delete(String path) => _send(() => dio.delete(path));

  Future<Map<String, dynamic>> put(String path, {Object? data}) =>
      _send(() => dio.put(path, data: data));

  Future<Map<String, dynamic>> _send(Future<Response> Function() call) async {
    try {
      return _json(await call());
    } on DioException catch (e) {
      throw ApiException(0, 'Cannot reach ${AppConfig.apiBaseUrl} : ${e.type.name} ${e.error ?? e.message}');
    }
  }

  Map<String, dynamic> _json(Response res) {
    final body = res.data is Map ? Map<String, dynamic>.from(res.data) : <String, dynamic>{};
    final code = res.statusCode ?? 0;
    if (code >= 400) {
      throw ApiException(code, body['error']?.toString() ?? 'Request failed');
    }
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
