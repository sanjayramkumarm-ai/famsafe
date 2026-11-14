import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'checkout_screen.dart';
import 'membership_api.dart';
import 'payment_history_screen.dart';
import 'plan_info.dart';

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
    if (_status == 'expired' && p.key == _purchased) return 'Renew Now';
    if (_cur == p.key) return 'Renew Now';
    if (planRank(_cur) > planRank(p.key)) return null;
    return 'Upgrade Now';
  }

  Future<void> _checkout(PlanInfo p, String label) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CheckoutScreen(planKey: p.key, renew: label == 'Renew Now')));
    if (mounted) _load();
  }

  void _details(PlanInfo p) {
    final label = _buttonLabel(p);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF111116),
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(radius: 24, backgroundColor: p.color, child: Icon(p.icon, color: Colors.white)),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                Text(p.price == 0 ? 'Free forever' : '\u20B9${p.price} / year', style: TextStyle(color: p.color, fontWeight: FontWeight.w700)),
              ])),
            ]),
            const SizedBox(height: 18),
            Text(p.members, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            for (final perk in p.perks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Icon(Icons.check_circle_rounded, color: p.color, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(perk, style: const TextStyle(color: Colors.white70, fontSize: 15))),
                ]),
              ),
            const SizedBox(height: 20),
            if (label != null)
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: p.color, foregroundColor: Colors.white),
                  onPressed: () { Navigator.pop(ctx); _checkout(p, label); },
                  child: Text('$label \u2022 \u20B9${p.price}'),
                ),
              )
            else if (p.key != 'free' && !_isOwner)
              const Text('Only the family owner can buy or renew a membership.', style: TextStyle(color: Colors.white54)),
          ]),
        ),
      ),
    );
  }

  Widget _banner() {
    final fmt = DateFormat('d MMM yyyy');
    final exp = _dt(_sub?['expiryDate']);
    final count = _sub?['memberCount'] ?? 0;
    final max = _sub?['maxMembers'] ?? 4;
    Color c; IconData icon; String title; String body;
    if (_status == 'expired') {
      c = const Color(0xFFE5484D); icon = Icons.error_outline_rounded;
      title = 'Membership expired';
      body = 'Expired on ${exp != null ? fmt.format(exp) : '-'}. Your family and SOS stay active, but new members are limited to 4. Renew to add more.';
    } else if (_status == 'active') {
      c = const Color(0xFF2E9E5B); icon = Icons.verified_rounded;
      title = '${_sub?['planName']} is active';
      body = 'Expires ${exp != null ? fmt.format(exp) : '-'} (${_sub?['daysLeft'] ?? 0} days left) \u2022 $count of $max members';
    } else {
      c = const Color(0xFF2E9E5B); icon = Icons.family_restroom_rounded;
      title = 'You are on the Free plan';
      body = '$count of $max members used';
    }
    final renewKey = _purchased;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.withValues(alpha: 0.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: c), const SizedBox(width: 10),
          Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16))),
        ]),
        const SizedBox(height: 6),
        Text(body, style: const TextStyle(color: Colors.white70)),
        if (_isOwner && renewKey != null) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white),
            onPressed: () => _checkout(planInfo(renewKey), 'Renew Now'),
            icon: const Icon(Icons.autorenew_rounded, size: 18),
            label: const Text('Renew Now'),
          ),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator(color: Colors.white));
    } else if (_error != null || _sub == null) {
      body = Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(_error ?? 'Could not load membership', style: const TextStyle(color: Colors.white70), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton(onPressed: _load, child: const Text('Retry')),
      ]));
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const Text('Keep your whole family safe', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Add more people to your family with a yearly plan.', style: TextStyle(color: Colors.white60)),
            const SizedBox(height: 16),
            _banner(),
            const SizedBox(height: 16),
            for (final p in kPlans) ...[
              _PlanCard(
                plan: p,
                isCurrent: p.key == _cur,
                label: _buttonLabel(p),
                ownerNote: p.key != 'free' && !_isOwner,
                onTap: () => _details(p),
                onButton: () { final l = _buttonLabel(p); if (l != null) _checkout(p, l); },
              ),
              const SizedBox(height: 14),
            ],
            const Center(child: Text('Secure payments by Razorpay \u2022 UPI, Cards, Net Banking', style: TextStyle(color: Colors.white38, fontSize: 12))),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black, foregroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        title: const Text('Membership Plans'),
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
  final String? label;
  final bool ownerNote;
  final VoidCallback onTap;
  final VoidCallback onButton;
  const _PlanCard({required this.plan, required this.isCurrent, required this.label, required this.ownerNote, required this.onTap, required this.onButton});

  @override
  Widget build(BuildContext context) {
    final p = plan;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.color, p.color.withValues(alpha: 0.6)]),
        ),
        child: Stack(children: [
          Positioned(right: -18, top: -18, child: Icon(p.icon, size: 130, color: Colors.white.withValues(alpha: 0.14))),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(p.title, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 1)),
                const SizedBox(width: 8),
                if (isCurrent)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                    child: Text('CURRENT', style: TextStyle(color: p.color, fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
              ]),
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('\u20B9${p.price}', style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900)),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(p.price == 0 ? '' : '/YEAR', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                ),
              ]),
              Text(p.members, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(p.tagline, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 14),
              if (label != null)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: p.color),
                    onPressed: onButton,
                    child: Text(label!, style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                )
              else
                Text(
                  p.key == 'free' ? 'Always available' : (ownerNote ? 'Only the family owner can upgrade' : 'Included in your plan'),
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}