import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../family/family_api.dart';
import 'checkout_screen.dart';
import 'membership_api.dart';
import 'membership_screen.dart';
import 'payment_history_screen.dart';
import 'plan_info.dart';

class MembershipCard extends StatefulWidget {
  final Color cardColor;
  final bool isOwner;
  final int memberCount;
  final VoidCallback? onChanged;
  const MembershipCard({super.key, required this.cardColor, required this.isOwner, required this.memberCount, this.onChanged});
  @override
  State<MembershipCard> createState() => _MembershipCardState();
}

class _MembershipCardState extends State<MembershipCard> {
  Map<String, dynamic>? _sub;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MembershipCard old) {
    super.didUpdateWidget(old);
    if (old.memberCount != widget.memberCount) _load();
  }

  Future<void> _load() async {
    try {
      final d = await MembershipApi.subscription();
      final s = d['subscription'];
      if (!mounted) return;
      setState(() => _sub = s is Map ? Map<String, dynamic>.from(s) : null);
    } catch (_) {}
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    await syncFamilyProvider(context);
    if (!mounted) return;
    await _load();
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final s = _sub;
    if (s == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final fmt = DateFormat('d MMM yyyy');
    final cur = '${s['plan']}';
    final status = '${s['status']}';
    final p = planInfo(cur);
    final purchased = s['purchasedPlan']?.toString();
    final count = (s['memberCount'] as num?)?.toInt() ?? 0;
    final max = (s['maxMembers'] as num?)?.toInt() ?? 4;
    final start = s['startDate'] != null ? DateTime.tryParse('${s['startDate']}')?.toLocal() : null;
    final exp = s['expiryDate'] != null ? DateTime.tryParse('${s['expiryDate']}')?.toLocal() : null;
    final amount = (s['amount'] as num?) ?? 0;
    final full = count >= max;

    Widget row(String a, String b, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(a, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant))),
            Text(b, style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: color)),
          ]),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: widget.cardColor, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Membership', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: p.color, borderRadius: BorderRadius.circular(20)),
            child: Text(p.title, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
          ),
        ]),
        const SizedBox(height: 8),
        row('Members', '$count of $max', color: full ? Colors.orange : null),
        row('Amount', amount == 0 ? 'Free' : '\u20B9$amount / year'),
        if (start != null && status != 'free') row('Purchased', fmt.format(start)),
        if (exp != null && status != 'free')
          row(status == 'expired' ? 'Expired on' : 'Expires', fmt.format(exp), color: status == 'expired' ? Colors.redAccent : null),
        if (full)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              widget.isOwner ? 'Your family is full. Upgrade to add more members.' : 'The family is full. Ask the owner to upgrade.',
              style: tt.bodySmall?.copyWith(color: Colors.orange, fontWeight: FontWeight.w600),
            ),
          ),
        if (status == 'expired')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Membership expired. Your family and SOS keep working, but new members are limited to 4.',
                style: tt.bodySmall?.copyWith(color: Colors.redAccent)),
          ),
        if (widget.isOwner) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (cur != 'premium_plus')
              FilledButton.icon(
                onPressed: () => _open(const MembershipScreen()),
                icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                label: const Text('Upgrade Plan'),
              ),
            if (purchased != null)
              FilledButton.tonalIcon(
                onPressed: () => _open(CheckoutScreen(planKey: purchased, renew: true)),
                icon: const Icon(Icons.autorenew_rounded, size: 18),
                label: const Text('Renew Plan'),
              ),
            OutlinedButton.icon(
              onPressed: () => _open(const PaymentHistoryScreen()),
              icon: const Icon(Icons.receipt_long_rounded, size: 18),
              label: const Text('Payment History'),
            ),
          ]),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Only the family owner can change the plan.', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ),
      ]),
    );
  }
}
