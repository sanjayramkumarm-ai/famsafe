import 'package:dio/dio.dart';

class ApiWarmup {
  static Future<void> ping() async {
    try {
      await Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 90),
        receiveTimeout: const Duration(seconds: 90),
      )).get('https://famsafe-feaf.onrender.com/health');
    } catch (_) {}
  }
}
