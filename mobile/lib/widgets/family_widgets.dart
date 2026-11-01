import 'package:flutter/material.dart';
import '../screens/trusted/trusted_widgets.dart';

/// Gradient header with family name, counts and your role.
class FamilyHeader extends StatelessWidget {
  const FamilyHeader({
    super.key,
    required this.name,
    required this.memberCount,
    required this.maxMembers,
    required this.sharingCount,
    required this.activeCodes,
    required this.roleLabel,
  });
  final String name, roleLabel;
  final int memberCount, maxMembers, sharingCount, activeCodes;

  Widget _stat(BuildContext c, IconData icon, String value, String label) => Expanded(
        child: Column(children: [
          Icon(icon, size: 20, color: Colors.white70),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [kViolet.withValues(alpha: 0.55), const Color(0xFF1B1530)],
        ),
        border: Border.all(color: kViolet.withValues(alpha: 0.35)),
      ),
      child: Column(children: [
        Row(children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), shape: BoxShape.circle),
            child: const Icon(Icons.family_restroom, size: 32, color: Colors.white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
                child: Text(roleLabel, style: const TextStyle(fontSize: 12, color: Colors.white)),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 18),
        Row(children: [
          _stat(context, Icons.people_outline, '$memberCount/$maxMembers', 'Members'),
          _stat(context, Icons.location_on_outlined, '$sharingCount', 'Sharing now'),
          _stat(context, Icons.vpn_key_outlined, '$activeCodes', 'Active codes'),
        ]),
      ]),
    );
  }
}

/// Round icon button with a label underneath.
class FamilyAction extends StatelessWidget {
  const FamilyAction({super.key, required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? kViolet;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: c.withValues(alpha: 0.18), shape: BoxShape.circle),
              child: Icon(icon, color: c),
            ),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 12)),
          ]),
        ),
      ),
    );
  }
}

/// Titled card that holds a list of rows.
class FamilySection extends StatelessWidget {
  const FamilySection({super.key, required this.title, required this.children, this.trailing});
  final String title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: trustedCard(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
            if (trailing != null) trailing!,
          ]),
          const SizedBox(height: 8),
          ...children,
        ]),
      ),
    );
  }
}

class RoleBadge extends StatelessWidget {
  const RoleBadge(this.role, {super.key});
  final String role;
  @override
  Widget build(BuildContext context) {
    final r = role.toLowerCase();
    final color = r == 'owner' ? const Color(0xFFE0A100) : (r == 'admin' ? kViolet : Colors.grey);
    final icon = r == 'owner' ? Icons.workspace_premium : (r == 'admin' ? Icons.shield_outlined : Icons.person_outline);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(role, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class SharingChip extends StatelessWidget {
  const SharingChip({super.key, required this.sharing});
  final bool sharing;
  @override
  Widget build(BuildContext context) {
    final color = sharing ? Colors.green : Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(sharing ? Icons.location_on : Icons.location_off, size: 13, color: color),
        const SizedBox(width: 4),
        Text(sharing ? 'Sharing' : 'Paused', style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

/// One member row: avatar with online dot, name, badges, optional menu.
class FamilyMemberCard extends StatelessWidget {
  const FamilyMemberCard({
    super.key,
    required this.name,
    required this.role,
    required this.sharing,
    this.isYou = false,
    this.online = false,
    this.lastSeen,
    this.menu,
  });
  final String name, role;
  final bool sharing, isYou, online;
  final String? lastSeen;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Stack(children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: kViolet.withValues(alpha: 0.35),
            child: Text(initialsOf(name), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: online ? Colors.green : Colors.grey,
                shape: BoxShape.circle,
                border: Border.all(color: trustedCard(context), width: 2),
              ),
            ),
          ),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(isYou ? '$name (You)' : name,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 4, children: [RoleBadge(role), SharingChip(sharing: sharing)]),
            if (lastSeen != null) ...[
              const SizedBox(height: 4),
              Text(lastSeen!, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ]),
        ),
        if (menu != null) menu!,
      ]),
    );
  }
}

/// One invitation row with a usage bar and revoke button.
class InviteCard extends StatelessWidget {
  const InviteCard({super.key, required this.codeEnding, required this.expires, required this.used, required this.max, this.onRevoke});
  final String codeEnding, expires;
  final int used, max;
  final VoidCallback? onRevoke;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(children: [
        Row(children: [
          const Icon(Icons.vpn_key_outlined),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Code ending in $codeEnding', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('Expires $expires', style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ]),
          ),
          if (onRevoke != null) TextButton(onPressed: onRevoke, child: const Text('Revoke')),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: max == 0 ? 0 : used / max, minHeight: 6),
            ),
          ),
          const SizedBox(width: 10),
          Text('$used/$max used', style: const TextStyle(fontSize: 12)),
        ]),
      ]),
    );
  }
}