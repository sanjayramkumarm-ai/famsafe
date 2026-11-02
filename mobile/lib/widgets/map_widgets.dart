import 'app_logo_mark.dart';
import 'package:flutter/material.dart';
import '../screens/trusted/trusted_widgets.dart';

class MapMember {
  const MapMember({required this.name, this.status, this.online = false});
  final String name;
  final String? status;
  final bool online;
}

/// Floating top bar: title, sharing pill, refresh.
class MapTopBar extends StatelessWidget {
  const MapTopBar({super.key, required this.sharing, required this.onToggleSharing, required this.onRefresh});
  final bool sharing;
  final ValueChanged<bool> onToggleSharing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Material(
      elevation: 6,
      color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        child: Row(children: [
          const AppLogoMark(height: 30),
          const SizedBox(width: 8),
          Text('FamSafe', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const Spacer(),
          GestureDetector(
            onTap: () => onToggleSharing(!sharing),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: (sharing ? Colors.green : Colors.grey).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.circle, size: 9, color: sharing ? Colors.green : Colors.grey),
                const SizedBox(width: 6),
                Text(sharing ? 'Sharing on' : 'Sharing off', style: tt.labelMedium),
              ]),
            ),
          ),
          IconButton(onPressed: onRefresh, icon: const Icon(Icons.refresh)),
        ]),
      ),
    );
  }
}

/// Horizontal row of member avatars.
class MemberStrip extends StatelessWidget {
  const MemberStrip({super.key, required this.members, this.onTap});
  final List<MapMember> members;
  final ValueChanged<MapMember>? onTap;

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: members.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final m = members[i];
          return GestureDetector(
            onTap: () => onTap?.call(m),
            child: Column(children: [
              Stack(children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: kViolet.withValues(alpha: 0.5),
                  child: Text(initialsOf(m.name), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: m.online ? Colors.green : Colors.grey,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.black, width: 2),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 4),
              Text(m.name.split(' ').first, style: const TextStyle(fontSize: 11, shadows: [Shadow(blurRadius: 4)])),
            ]),
          );
        },
      ),
    );
  }
}

/// Round translucent map button.
class MapFab extends StatelessWidget {
  const MapFab({super.key, required this.icon, required this.onTap, this.tooltip});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip ?? '',
        child: Material(
          elevation: 4,
          shape: const CircleBorder(),
          color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.94),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(12), child: Icon(icon, size: 22)),
          ),
        ),
      );
}

/// Bottom sheet for choosing the map style. Returns 0 standard, 1 dark, 2 satellite.
Future<int?> showMapLayerSheet(BuildContext context, int current) {
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (c) {
      Widget opt(int i, IconData icon, String label) => ListTile(
            leading: Icon(icon),
            title: Text(label),
            trailing: current == i ? const Icon(Icons.check_circle, color: kViolet) : null,
            onTap: () => Navigator.pop(c, i),
          );
      return SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          opt(0, Icons.map_outlined, 'Standard'),
          opt(1, Icons.dark_mode_outlined, 'Dark'),
          opt(2, Icons.satellite_alt_outlined, 'Satellite'),
          const SizedBox(height: 8),
        ]),
      );
    },
  );
}

/// Draggable family panel at the bottom of the map.
class FamilyPanel extends StatelessWidget {
  const FamilyPanel({super.key, required this.members, this.onTap});
  final List<MapMember> members;
  final ValueChanged<MapMember>? onTap;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return DraggableScrollableSheet(
      initialChildSize: 0.12,
      minChildSize: 0.12,
      maxChildSize: 0.5,
      builder: (context, controller) => Material(
        elevation: 12,
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: ListView(controller: controller, padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
          Center(
            child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey, borderRadius: BorderRadius.circular(2))),
          ),
          const SizedBox(height: 10),
          Text('Family (${members.length})', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (members.isEmpty)
            const Padding(padding: EdgeInsets.fromLTRB(0, 12, 170, 12), child: Text('Nobody is sharing yet.')),
          for (final m in members)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => onTap?.call(m),
              leading: CircleAvatar(backgroundColor: kViolet.withValues(alpha: 0.4), child: Text(initialsOf(m.name))),
              title: Text(m.name),
              subtitle: Text(m.status ?? (m.online ? 'Online' : 'Offline')),
              trailing: Icon(Icons.circle, size: 10, color: m.online ? Colors.green : Colors.grey),
            ),
        ]),
      ),
    );
  }
}