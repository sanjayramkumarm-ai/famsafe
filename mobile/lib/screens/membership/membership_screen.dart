import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'checkout_screen.dart';
import 'membership_api.dart';
import 'payment_history_screen.dart';
import 'plan_info.dart';

const _surface = Color(0xFF111116);
const _border = Color(0xFF26262E);

class MembershipScreen extends StatefulWidget {
  const MembershipScreen({super.key});
  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _sub;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final d = await MembershipApi.subscription();
      final s = d['subscription'];
      if (!mounted) return;
      setState(() { _sub = s is Map ? Map<String, dynamic>.from(s) : null; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = MembershipApi.errorText(e); });
    }
  }

  String get _cur => '${_sub?['plan'] ?? 'free'}';
  String get _status => '${_sub?['status'] ?? 'free'}';
  String? get _purchased => _sub?['purchasedPlan']?.toString();
  bool get _isOwner => _sub?['isOwner'] == true;
  DateTime? _dt(dynamic v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

  String? _buttonLabel(PlanInfo p) {
    if (p.key == 'free' || !_isOwner) return null;
    if (_status == 'expired' && p.key == _purchased) return 'Renew';
    if (_cur == p.key) return 'Renew';
    if (planRank(_cur) > planRank(p.key)) return null;
    return 'Upgrade';
  }

  Future<void> _checkout(PlanInfo p, String label) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CheckoutScreen(planKey: p.key, renew: label == 'Renew')));
    if (mounted) _load();
  }

  Widget _banner() {
    final fmt = DateFormat('d MMM yyyy');
    final exp = _dt(_sub?['expiryDate']);
    final count = _sub?['memberCount'] ?? 0;
    final max = _sub?['maxMembers'] ?? 4;
    final over = _sub?['overLimit'] == true;
    Color c; IconData icon; String title; String body;
    if (_status == 'expired') {
      c = const Color(0xFFE5484D); icon = Icons.error_outline_rounded;
      title = 'Membership expired';
      body = 'Expired on ${exp != null ? fmt.format(exp) : '-'}. Your family and SOS keep working. Renew to add more members.';
    } else if (_status == 'active') {
      c = const Color(0xFF2E9E5B); icon = Icons.verified_rounded;
      title = '${_sub?['planName']} plan active';
      body = 'Valid until ${exp != null ? fmt.format(exp) : '-'} (${_sub?['daysLeft'] ?? 0} days left). $count of $max members.';
    } else if (over) {
      c = const Color(0xFFF5A524); icon = Icons.info_outline_rounded;
      title = 'Free plan: $count members';
      body = 'The Free plan covers $max members. Everyone stays in your family, but upgrade to add more people.';
    } else {
      c = const Color(0xFF2E9E5B); icon = Icons.family_restroom_rounded;
      title = 'Free plan';
      body = '$count of $max members used.';
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface, borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.withValues(alpha: 0.45)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: c, size: 22),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 4),
          Text(body, style: const TextStyle(color: Colors.white60, fontSize: 13, height: 1.35)),
        ])),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator(color: Colors.white));
    } else if (_error != null || _sub == null) {
      body = Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error ?? 'Could not load membership', style: const TextStyle(color: Colors.white70), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: _load, child: const Text('Retry')),
        ]),
      ));
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            const Text('Choose your plan', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('One yearly payment by the family owner. SOS and live location stay on every plan.',
                style: TextStyle(color: Colors.white54, fontSize: 13, height: 1.35)),
            const SizedBox(height: 16),
            _banner(),
            const SizedBox(height: 16),
            for (final p in kPlans) ...[
              _PlanCard(
                plan: p,
                isCurrent: p.key == _cur,
                popular: p.key == 'premium' && _cur == 'free',
                label: _buttonLabel(p),
                ownerNote: p.key != 'free' && !_isOwner,
                onButton: () { final l = _buttonLabel(p); if (l != null) _checkout(p, l); },
              ),
              const SizedBox(height: 14),
            ],
            const SizedBox(height: 4),
            const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.lock_outline_rounded, size: 14, color: Colors.white30),
              SizedBox(width: 6),
              Text('Secure payments by Razorpay', style: TextStyle(color: Colors.white30, fontSize: 12)),
            ]),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black, foregroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        title: const Text('Membership'),
        actions: [
          if (_isOwner)
            IconButton(
              tooltip: 'Payment history',
              icon: const Icon(Icons.receipt_long_rounded),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PaymentHistoryScreen())),
            ),
        ],
      ),
      body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: body))),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final PlanInfo plan;
  final bool isCurrent;
  final bool popular;
  final String? label;
  final bool ownerNote;
  final VoidCallback onButton;
  const _PlanCard({required this.plan, required this.isCurrent, required this.popular, required this.label, required this.ownerNote, required this.onButton});

  Widget _pill(String t, Color c, {bool filled = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: filled ? c : c.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(t, style: TextStyle(color: filled ? Colors.white : c, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
      );

  @override
  Widget build(BuildContext context) {
    final p = plan;
    final highlight = isCurrent || popular;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: highlight ? p.color : _border, width: highlight ? 1.6 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: p.color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
            child: Icon(p.icon, color: p.color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(p.title, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 0.8))),
          if (isCurrent) _pill('CURRENT', p.color, filled: true)
          else if (popular) _pill('MOST POPULAR', p.color),
        ]),
        const SizedBox(height: 18),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('\u20B9${p.price}', style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800, height: 1)),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(p.price == 0 ? 'forever' : 'per year', style: const TextStyle(color: Colors.white54, fontSize: 13)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(p.members, style: TextStyle(color: p.color, fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        const Divider(color: _border, height: 1),
        const SizedBox(height: 12),
        for (final perk in p.perks)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.check_rounded, color: p.color, size: 18),
              const SizedBox(width: 10),
              Expanded(child: Text(perk, style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.3))),
            ]),
          ),
        const SizedBox(height: 14),
        if (label != null)
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: p.color, foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: onButton,
              child: Text('$label \u2022 \u20B9${p.price}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ),
          )
        else
          Text(
            p.key == 'free' ? 'Included for every family' : (ownerNote ? 'Only the family owner can upgrade' : 'Included in your plan'),
            style: const TextStyle(color: Colors.white38, fontSize: 13),
          ),
      ]),
    );
  }
}