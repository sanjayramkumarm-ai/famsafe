import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'membership_api.dart';
import 'plan_info.dart';

class PaymentHistoryScreen extends StatefulWidget {
  const PaymentHistoryScreen({super.key});
  @override
  State<PaymentHistoryScreen> createState() => _PaymentHistoryScreenState();
}

class _PaymentHistoryScreenState extends State<PaymentHistoryScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await MembershipApi.history();
      if (!mounted) return;
      setState(() { _rows = r; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = MembershipApi.errorText(e); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM yyyy, h:mm a');
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator(color: Colors.white));
    } else if (_error != null) {
      body = Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(_error!, style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 12),
        FilledButton(onPressed: _load, child: const Text('Retry')),
      ]));
    } else if (_rows.isEmpty) {
      body = const Center(child: Text('No payments yet', style: TextStyle(color: Colors.white54)));
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: _rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final r = _rows[i];
            final p = planInfo('${r['plan']}');
            final paid = r['status'] == 'paid';
            final when = DateTime.tryParse('${r['paidAt'] ?? r['createdAt']}')?.toLocal();
            final pid = '${r['razorpayPaymentId'] ?? r['razorpayOrderId'] ?? ''}';
            final c = paid ? const Color(0xFF2E9E5B) : const Color(0xFFE5484D);
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: const Color(0xFF14141C), borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                CircleAvatar(backgroundColor: p.color, child: Icon(p.icon, color: Colors.white, size: 20)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${p.title} \u2022 ${r['kind'] == 'renew' ? 'Renewal' : (r['kind'] == 'upgrade' ? 'Upgrade' : 'Purchase')}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  Text(when != null ? fmt.format(when) : '', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  if (pid.isNotEmpty) Text(pid, style: const TextStyle(color: Colors.white38, fontSize: 11)),
                ])),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('\u20B9${r['amount']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  Text(paid ? 'Paid' : 'Failed', style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
                ]),
              ]),
            );
          },
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, surfaceTintColor: Colors.transparent, title: const Text('Payment History')),
      body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: body))),
    );
  }
}