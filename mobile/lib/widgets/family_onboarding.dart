import 'package:flutter/material.dart';

/// Landing view for people who are not in a family yet.
class FamilyOnboarding extends StatelessWidget {
  const FamilyOnboarding({super.key, required this.onCreate, required this.onJoin, this.bottomPadding = 24});
  final VoidCallback onCreate, onJoin;
  final double bottomPadding;

  static const _features = <(IconData, String, String)>[
    (Icons.location_on_rounded, 'Live location', 'See family members on the map as they move, only while they choose to share.'),
    (Icons.lock_rounded, 'Private family code', 'Only people with your code can join. You choose the family size.'),
    (Icons.notifications_active_rounded, 'SOS and check-ins', 'Alert your family and trusted contacts when you need help.'),
    (Icons.route_rounded, 'Journey sharing', 'Share a trip with its destination and expected arrival time.'),
  ];

  static const _steps = <(String, String)>[
    ('Create or join', 'Start a family, or join one with the code you were given.'),
    ('Invite your people', 'Share your private family code with the people you trust.'),
    ('Share when you choose', 'Everyone controls their own location sharing and can stop it any time.'),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 24, 20, bottomPadding),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [cs.primary.withValues(alpha: 0.35), cs.secondary.withValues(alpha: 0.25)],
                  ),
                  border: Border.all(color: cs.primary.withValues(alpha: 0.4)),
                ),
                child: Icon(Icons.family_restroom_rounded, size: 56, color: cs.primary),
              ),
            ),
            const SizedBox(height: 20),
            Text('Keep your family safe, together',
                textAlign: TextAlign.center, style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Create a private family or join one to share your location with the people you trust.',
                textAlign: TextAlign.center, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 24),
            FilledButton.icon(onPressed: onCreate, icon: const Icon(Icons.add_rounded), label: const Text('Create a family')),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onJoin,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.vpn_key_rounded),
              label: const Text('Join with a code'),
            ),
            const SizedBox(height: 28),
            Text('What you get', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Card(
              color: cs.surfaceContainerHigh,
              child: Column(children: [
                for (var i = 0; i < _features.length; i++) ...[
                  if (i > 0) Divider(height: 1, indent: 68, color: cs.outlineVariant.withValues(alpha: 0.4)),
                  ListTile(
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
                      child: Icon(_features[i].$1, color: cs.primary, size: 22),
                    ),
                    title: Text(_features[i].$2, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(_features[i].$3),
                  ),
                ],
              ]),
            ),
            const SizedBox(height: 24),
            Text('How it works', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            for (var i = 0; i < _steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: cs.primary,
                    child: Text('${i + 1}', style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_steps[i].$1, style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(_steps[i].$2, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ]),
                  ),
                ]),
              ),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.shield_outlined, size: 16, color: cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Flexible(
                child: Text('Your location is never shared unless you turn it on.',
                    textAlign: TextAlign.center, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}