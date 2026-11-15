import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../../services/api_service.dart';
import 'membership_api.dart';
import 'plan_info.dart';

enum _Stage { review, creating, paying, verifying }
enum ResultKind { success, failed, pending }

class CheckoutScreen extends StatefulWidget {
  final String planKey;
  final bool renew;
  const CheckoutScreen({super.key, required this.planKey, this.renew = false});
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  late final Razorpay _rzp;
  _Stage _stage = _Stage.review;
  String? _orderId;

  @override
  void initState() {
    super.initState();
    _rzp = Razorpay();
    _rzp.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onSuccess);
    _rzp.on(Razorpay.EVENT_PAYMENT_ERROR, _onError);
  }

  @override
  void dispose() {
    _rzp.clear();
    super.dispose();
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));

  void _goResult(ResultKind kind, {String message = '', Map<String, dynamic>? sub}) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => PaymentResultScreen(kind: kind, planKey: widget.planKey, message: message, subscription: sub)));
  }

  Future<void> _pay() async {
    if (_stage != _Stage.review) return;
    setState(() => _stage = _Stage.creating);
    try {
      final o = await MembershipApi.createOrder(widget.planKey);
      _orderId = '${o['orderId']}';
      final pre = o['prefill'] is Map ? Map<String, dynamic>.from(o['prefill']) : <String, dynamic>{};
      final prefill = <String, String>{};
      if ('${pre['email'] ?? ''}'.isNotEmpty) prefill['email'] = '${pre['email']}';
      if ('${pre['contact'] ?? ''}'.isNotEmpty) prefill['contact'] = '${pre['contact']}';
      if (!mounted) return;
      setState(() => _stage = _Stage.paying);
      _rzp.open({
        'key': o['keyId'],
        'order_id': o['orderId'],
        'amount': (o['amount'] as num).toInt(),
        'currency': 'INR',
        'name': 'FamSafe',
        'description': '${o['planName']} membership (1 year)',
        'prefill': prefill,
        'theme': {'color': '#7B2FF7'},
        'retry': {'enabled': true, 'max_count': 2},
        'timeout': 600,
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _stage = _Stage.review);
      _snack(MembershipApi.errorText(e));
    }
  }

  // The app never activates anything itself. It hands the result to the server to verify.
  Future<void> _onSuccess(PaymentSuccessResponse r) async {
    if (!mounted) return;
    setState(() => _stage = _Stage.verifying);
    final orderId = r.orderId ?? _orderId;
    if (orderId == null || r.paymentId == null || r.signature == null) {
      _goResult(ResultKind.pending, message: 'We received your payment. Your membership will activate shortly.');
      return;
    }
    try {
      final d = await MembershipApi.verify(orderId: orderId, paymentId: r.paymentId!, signature: r.signature!);
      final s = d['subscription'];
      _goResult(ResultKind.success, sub: s is Map ? Map<String, dynamic>.from(s) : null);
    } on ApiException catch (e) {
      if (e.statusCode >= 400 && e.statusCode < 500) {
        _goResult(ResultKind.failed, message: e.message);
      } else {
        _goResult(ResultKind.pending,
            message: 'We could not confirm your payment yet. If money was deducted, your membership will activate automatically within a few minutes.');
      }
    } catch (_) {
      _goResult(ResultKind.pending,
          message: 'We could not confirm your payment yet. If money was deducted, your membership will activate automatically within a few minutes.');
    }
  }

  void _onError(PaymentFailureResponse r) {
    final cancelled = r.code == Razorpay.PAYMENT_CANCELLED;
    if (_orderId != null) MembershipApi.reportFailed(_orderId!, cancelled ? 'cancelled' : (r.message ?? 'failed'));
    _goResult(ResultKind.failed,
        message: cancelled
            ? 'You cancelled the payment. You have not been charged.'
            : (r.message ?? 'The payment could not be completed. If money was deducted, your bank will refund it.'));
  }

  @override
  Widget build(BuildContext context) {
    final p = planInfo(widget.planKey);
    final busy = _stage != _Stage.review;
    final text = switch (_stage) {
      _Stage.creating => 'Preparing your order...',
      _Stage.paying => 'Waiting for payment...',
      _Stage.verifying => 'Verifying your payment.\nPlease do not close the app.',
      _Stage.review => '',
    };
    const surface = Color(0xFF111116);
    const border = Color(0xFF26262E);
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black, foregroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          title: Text(widget.renew ? 'Renew membership' : 'Checkout'),
        ),
        body: Stack(children: [
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
                  const Text('Order summary', style: TextStyle(color: Colors.white54, fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: border)),
                    child: Row(children: [
                      Container(
                        width: 48, height: 48,
                        decoration: BoxDecoration(color: p.color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
                        child: Icon(p.icon, color: p.color, size: 26),
                      ),
                      const SizedBox(width: 14),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${p.title} plan', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(p.members, style: TextStyle(color: p.color, fontSize: 13.5, fontWeight: FontWeight.w600)),
                      ])),
                      Text('\u20B9${p.price}', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: border)),
                    child: Column(children: [
                      _row('Billing', 'Yearly'),
                      _row('Validity', '365 days'),
                      _row('Type', widget.renew ? 'Renewal' : 'New purchase'),
                      const Divider(color: border, height: 26),
                      _row('Total due', '\u20B9${p.price}', bold: true),
                    ]),
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.color, foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: busy ? null : _pay,
                    child: Text('Pay \u20B9${p.price}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 16),
                  const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.lock_outline_rounded, size: 14, color: Colors.white30),
                    SizedBox(width: 6),
                    Text('Secured by Razorpay \u2022 UPI, Cards, Net Banking', style: TextStyle(color: Colors.white30, fontSize: 12)),
                  ]),
                ]),
              ),
            ),
          ),
          if (busy)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.85),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const CircularProgressIndicator(color: Colors.white),
                    const SizedBox(height: 18),
                    Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _row(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(a, style: TextStyle(color: bold ? Colors.white : Colors.white54, fontSize: bold ? 16 : 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w400))),
          Text(b, style: TextStyle(color: Colors.white, fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: bold ? 20 : 14)),
        ]),
      );
}
class PaymentResultScreen extends StatelessWidget {
  final ResultKind kind;
  final String planKey;
  final String message;
  final Map<String, dynamic>? subscription;
  const PaymentResultScreen({super.key, required this.kind, required this.planKey, this.message = '', this.subscription});

  @override
  Widget build(BuildContext context) {
    final p = planInfo(planKey);
    final ok = kind == ResultKind.success;
    final pending = kind == ResultKind.pending;
    final color = ok ? const Color(0xFF2E9E5B) : (pending ? const Color(0xFFF5A524) : const Color(0xFFE5484D));
    final icon = ok ? Icons.check_circle_rounded : (pending ? Icons.schedule_rounded : Icons.cancel_rounded);
    final title = ok ? 'Payment Successful' : (pending ? 'Payment Received' : 'Payment Failed');
    final exp = subscription?['expiryDate'] != null ? DateTime.tryParse('${subscription!['expiryDate']}')?.toLocal() : null;
    final sub = ok
        ? '${p.title} is now active${exp != null ? ' until ${DateFormat('d MMM yyyy').format(exp)}' : ''}. You can now add up to ${p.key == 'premium_plus' ? 12 : 8} members.'
        : message;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 120, height: 120,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.15)),
                child: Icon(icon, size: 72, color: color),
              ),
              const SizedBox(height: 24),
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 15)),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white),
                  onPressed: () {
                    if (kind == ResultKind.failed) {
                      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => CheckoutScreen(planKey: planKey)));
                    } else {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                    }
                  },
                  child: Text(kind == ResultKind.failed ? 'Try Again' : 'Done'),
                ),
              ),
              if (kind == ResultKind.failed)
                TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back to plans')),
            ]),
          ),
        ),
      ),
    );
  }
}