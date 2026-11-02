import 'package:flutter/material.dart';

Color famAvatarColor(String name) {
  const colors = [
    Color(0xFF7C4DFF), Color(0xFF26A69A), Color(0xFFEF6C00),
    Color(0xFF1E88E5), Color(0xFFD81B60), Color(0xFF43A047),
  ];
  var h = 0;
  for (final c in name.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return colors[h % colors.length];
}

class FamPill extends StatelessWidget {
  const FamPill({super.key, required this.label, required this.color, this.icon});
  final String label;
  final Color color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 4)],
          Text(label, style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w600)),
        ]),
      );
}

class FamCard extends StatelessWidget {
  const FamCard({super.key, required this.child, this.color, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final Color? color;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(22),
        ),
        child: child,
      );
}

class FamHeader extends StatelessWidget {
  const FamHeader({
    super.key,
    required this.name,
    required this.roleLabel,
    required this.members,
    required this.maxMembers,
    required this.sharing,
    required this.codes,
  });
  final String name, roleLabel;
  final int members, maxMembers, sharing, codes;

  Widget _stat(IconData icon, String value, String label) => Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: Colors.white70),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final divider = Container(width: 1, height: 36, color: Colors.white24);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF6A43E0), Color(0xFF2E1A6B)],
        ),
      ),
      child: Column(children: [
        Row(children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.18)),
            child: const Icon(Icons.family_restroom_rounded, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
                child: Text(roleLabel, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            _stat(Icons.groups_2_outlined, '$members/$maxMembers', 'Members'),
            divider,
            _stat(Icons.location_on_outlined, '$sharing', 'Sharing'),
            divider,
            _stat(Icons.key_outlined, '$codes', 'Codes'),
          ]),
        ),
      ]),
    );
  }
}

class FamActionTile extends StatelessWidget {
  const FamActionTile({super.key, required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = color ?? cs.primary;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: cs.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Opacity(
                opacity: onTap == null ? 0.5 : 1,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, color: c, size: 24),
                  const SizedBox(height: 6),
                  Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FamInviteTile extends StatelessWidget {
  const FamInviteTile({
    super.key,
    required this.codeEnding,
    required this.expires,
    required this.used,
    required this.max,
    required this.onRevoke,
  });
  final String codeEnding, expires;
  final int used, max;
  final VoidCallback? onRevoke;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
      child: Column(children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(shape: BoxShape.circle, color: cs.primary.withValues(alpha: 0.16)),
            child: Icon(Icons.vpn_key_rounded, size: 20, color: cs.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Code ending in $codeEnding', style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
              Text('Expires $expires', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ]),
          ),
          TextButton(
            onPressed: onRevoke,
            style: TextButton.styleFrom(foregroundColor: cs.error),
            child: const Text('Revoke'),
          ),
        ]),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: max > 0 ? used / max : 0, minHeight: 6),
              ),
            ),
            const SizedBox(width: 10),
            Text('$used/$max used', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        ),
      ]),
    );
  }
}

class FamMemberTile extends StatelessWidget {
  const FamMemberTile({
    super.key,
    required this.name,
    required this.roleLabel,
    required this.roleKey,
    required this.sharing,
    required this.isYou,
    required this.online,
    this.status,
    this.onTap,
    this.menu,
  });
  final String name, roleLabel, roleKey;
  final bool sharing, isYou, online;
  final String? status;
  final VoidCallback? onTap;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final color = famAvatarColor(name);
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    final r = roleKey.toLowerCase();
    final roleColor = r == 'owner' ? const Color(0xFFE0A100) : (r == 'admin' ? cs.primary : cs.outline);
    final roleIcon = r == 'owner' ? Icons.workspace_premium : (r == 'admin' ? Icons.shield_outlined : null);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: color.withValues(alpha: 0.22),
              child: Text(initial, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 18)),
            ),
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: online ? Colors.green : Colors.grey,
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.surfaceContainer, width: 2),
                ),
              ),
            ),
          ]),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(isYou ? '$name (You)' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 8),
                FamPill(label: roleLabel, color: roleColor, icon: roleIcon),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                Icon(sharing ? Icons.location_on_rounded : Icons.location_off_rounded,
                    size: 14, color: sharing ? Colors.green : cs.outline),
                const SizedBox(width: 4),
                Text(sharing ? 'Sharing location' : 'Not sharing',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ]),
              if (status != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(status!, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ),
            ]),
          ),
          if (menu != null) menu!,
        ]),
      ),
    );
  }
}