import '../../services/api_service.dart';

class MembershipApi {
  static Future<Map<String, dynamic>> subscription() =>
      ApiService.instance.get('/api/family/subscription');

  static Future<Map<String, dynamic>> createOrder(String plan) =>
      ApiService.instance.post('/api/payment/create-order', data: {'plan': plan});

  static Future<Map<String, dynamic>> verify({
    required String orderId, required String paymentId, required String signature,
  }) =>
      ApiService.instance.post('/api/payment/verify', data: {
        'razorpay_order_id': orderId,
        'razorpay_payment_id': paymentId,
        'razorpay_signature': signature,
      });

  // Only records a cancelled/failed checkout. It can never activate anything.
  static Future<void> reportFailed(String orderId, String reason) async {
    try {
      await ApiService.instance.post('/api/payment/failed',
          data: {'razorpay_order_id': orderId, 'reason': reason});
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> history() async {
    final d = await ApiService.instance.get('/api/payment/history');
    final p = d['payments'];
    return p is List ? p.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
  }

  static String errorText(Object e) =>
      e is ApiException ? e.message : 'Could not reach the server. Check your connection and try again.';
}