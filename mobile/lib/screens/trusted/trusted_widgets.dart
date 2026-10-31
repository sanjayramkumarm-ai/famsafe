import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'trusted_api.dart';

const kViolet = Color(0xFF7C4DFF);
const kIndigo = Color(0xFF3F51B5);
const _kNavyBg = Color(0xFF000000);
const _kNavyCard = Color(0xFF14141C);

bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color trustedBg(BuildContext c) => _isDark(c) ? _kNavyBg : Theme.of(c).colorScheme.surface;
Color trustedCard(BuildContext c) => _isDark(c) ? _kNavyCard : Theme.of(c).colorScheme.surfaceContainerLow;

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.icon, this.label, this.color, {super.key});
  final IconData icon;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
        ]),
      );
}

class VerificationChip extends StatelessWidget {
  const VerificationChip(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    IconData icon;
    String label;
    Color color;
    switch (status) {
      case 'verified':
        icon = Icons.verified_rounded;
        label = 'Verified';
        color = const Color(0xFF2E9E6B);
        break;
      case 'pending':
        icon = Icons.hourglass_top_rounded;
        label = 'Code sent';
        color = const Color(0xFFE0A100);
        break;
      default:
        icon = Icons.error_outline_rounded;
        label = 'Not verified';
        color = const Color(0xFFE0653B);
    }
    return StatusPill(icon, label, color);
  }
}

class PriorityBadge extends StatelessWidget {
  const PriorityBadge(this.priority, {super.key});
  final int priority;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Emergency priority $priority (1 is alerted first)',
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: kIndigo,
            child: Text('$priority', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 4),
          Text('Priority', style: Theme.of(context).textTheme.labelSmall),
        ]),
      );
}

class LabeledDropdown<T> extends StatelessWidget {
  const LabeledDropdown({
    super.key, required this.label, required this.value, required this.items,
    required this.onChanged, this.icon,
  });
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          prefixIcon: icon == null ? null : Icon(icon),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(value: value, isExpanded: true, items: items, onChanged: onChanged),
        ),
      );
}

class ContactCard extends StatelessWidget {
  const ContactCard({super.key, required this.contact, required this.onTap});
  final TrustedContact contact;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Card(
      color: trustedCard(context),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: kViolet.withValues(alpha: 0.22),
              child: Text(initialsOf(contact.name), style: const TextStyle(color: kViolet, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(contact.name, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('${contact.relationship}  \u00b7  ${contact.phoneMasked}', style: tt.bodySmall),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  VerificationChip(contact.status),
                  StatusPill(
                    contact.receiveSos ? Icons.notifications_active_rounded : Icons.notifications_off_outlined,
                    contact.receiveSos ? 'SOS on' : 'SOS off',
                    contact.receiveSos ? kViolet : Colors.grey,
                  ),
                ]),
              ]),
            ),
            const SizedBox(width: 8),
            PriorityBadge(contact.priority),
          ]),
        ),
      ),
    );
  }
}

class TrustedEmptyState extends StatelessWidget {
  const TrustedEmptyState({super.key, required this.onAdd});
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [kViolet.withValues(alpha: 0.35), kIndigo.withValues(alpha: 0.35)]),
            ),
            child: const Icon(Icons.contact_emergency_rounded, size: 56, color: kViolet),
          ),
          const SizedBox(height: 20),
          Text('No trusted contacts yet', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('People who can receive your emergency alerts.', textAlign: TextAlign.center, style: tt.bodyMedium),
          const SizedBox(height: 4),
          Text('Add someone you trust, then verify their phone number.', textAlign: TextAlign.center, style: tt.bodySmall),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: onAdd, icon: const Icon(Icons.person_add_alt_1_rounded), label: const Text('Add Your First Contact')),
        ]),
      ),
    );
  }
}

class TrustedErrorState extends StatelessWidget {
  const TrustedErrorState({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_rounded, size: 48, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Try again')),
          ]),
        ),
      );
}

Future<bool> confirmDeleteContact(BuildContext context, String name) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Delete $name?'),
      content: const Text('They will no longer receive your SOS alerts. This cannot be undone.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return r == true;
}

class VerificationSuccess extends StatelessWidget {
  const VerificationSuccess({super.key, required this.name, required this.onDone});
  final String name;
  final VoidCallback onDone;
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.verified_rounded, size: 72, color: Color(0xFF2E9E6B)),
      const SizedBox(height: 16),
      Text('$name is verified', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Text('They can now receive your SOS alerts if SOS alerts are switched on for them.', textAlign: TextAlign.center, style: tt.bodyMedium),
      const SizedBox(height: 24),
      FilledButton(onPressed: onDone, child: const Text('Done')),
    ]);
  }
}

class SetupRequiredCard extends StatelessWidget {
  const SetupRequiredCard({super.key});
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Card(
      color: trustedCard(context),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.settings_suggest_rounded, size: 40, color: Color(0xFFE0A100)),
          const SizedBox(height: 12),
          Text('Phone verification is not set up', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('The server has no SMS verification provider configured, so this number cannot be verified yet. '
              'Nothing has been marked as verified.'),
          const SizedBox(height: 12),
          Text('Server setup (server/.env): FAMSAFE_TWILIO_ACCOUNT_SID, FAMSAFE_TWILIO_AUTH_TOKEN, FAMSAFE_TWILIO_VERIFY_SERVICE_SID. '
              'Then restart the server.', style: tt.bodySmall),
        ]),
      ),
    );
  }
}

String formatDate(DateTime d) => DateFormat('d MMM yyyy').format(d.toLocal());