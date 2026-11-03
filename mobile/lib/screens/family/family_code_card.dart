import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'invite_code_view.dart';

class FamilyCodeCard extends StatelessWidget {
  const FamilyCodeCard({
    super.key,
    required this.cardColor,
    required this.familyName,
    required this.code,
    required this.ownerName,
    required this.canShare,
    this.onRegenerate,
  });
  final Color cardColor;
  final String familyName;
  final String? code;
  final String ownerName;
  final bool canShare;
  final VoidCallback? onRegenerate;

  void _snack(BuildContext c, String m) {
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
  }

  Future<void> _copy(BuildContext c) async {
    await Clipboard.setData(ClipboardData(text: InviteCodeCard.pretty(code!)));
    if (c.mounted) _snack(c, 'Family code copied');
  }

  Future<void> _share(BuildContext c) async {
    try {
      await Share.share('Join "$familyName" on FamSafe!\nFamily code: ${InviteCodeCard.pretty(code!)}',
          subject: 'Join my family on FamSafe');
    } catch (_) {
      if (c.mounted) _snack(c, 'Sharing is not available here. Use Copy instead.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Card(
      color: cardColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Family code', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
            if (onRegenerate != null)
              IconButton(tooltip: 'Generate a new code', onPressed: onRegenerate, icon: const Icon(Icons.autorenew_rounded)),
          ]),
          Text(familyName, style: tt.bodyMedium),
          Text('Owner: $ownerName', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          Center(
            child: code == null
                ? Text('Code not available. Pull down to refresh.', style: tt.bodyMedium)
                : SelectableText(
                    InviteCodeCard.pretty(code!),
                    textAlign: TextAlign.center,
                    style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 3, color: cs.primary),
                  ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: code == null ? null : () => _copy(context),
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copy'),
              ),
            ),
            if (canShare) ...[
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: code == null ? null : () => _share(context),
                  icon: const Icon(Icons.share_rounded),
                  label: const Text('Share'),
                ),
              ),
            ],
          ]),
        ]),
      ),
    );
  }
}

class CapacityCard extends StatelessWidget {
  const CapacityCard({
    super.key,
    required this.cardColor,
    required this.count,
    required this.max,
    required this.maxAllowed,
    required this.isOwner,
    required this.busy,
    required this.onChange,
  });
  final Color cardColor;
  final int count, max, maxAllowed;
  final bool isOwner, busy;
  final void Function(int) onChange;

  Widget _stat(BuildContext c, String label, int v) {
    final tt = Theme.of(c).textTheme;
    return Expanded(
      child: Column(children: [
        Text('$v', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 2),
        Text(label, textAlign: TextAlign.center, style: tt.bodySmall),
      ]),
    );
  }

  Future<void> _pick(BuildContext context) async {
    int selected = max;
    final n = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Family capacity', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text('Choose how many people can be in this family, including you. There are $count in the family now.'),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 4; i <= maxAllowed; i++)
                  ChoiceChip(
                    label: Text('$i members'),
                    selected: selected == i,
                    onSelected: i < count ? null : (_) => setM(() => selected = i),
                  ),
              ]),
              const SizedBox(height: 8),
              Text('Options below the current member count are disabled. Lowering the limit never removes anyone.',
                  style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: selected == max ? null : () => Navigator.pop(ctx, selected),
                  child: const Text('Save capacity'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
    if (n != null) onChange(n);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final avail = max > count ? max - count : 0;
    return Card(
      color: cardColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Family capacity', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Row(children: [
            _stat(context, 'Current members', count),
            _stat(context, 'Maximum members', max),
            _stat(context, 'Available spaces', avail),
          ]),
          if (avail == 0) ...[
            const SizedBox(height: 10),
            Text('The family is full. Nobody new can join until space is made.',
                style: tt.bodySmall?.copyWith(color: cs.error)),
          ],
          const SizedBox(height: 12),
          if (isOwner)
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: busy ? null : () => _pick(context),
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Change capacity'),
              ),
            )
          else
            Text('Only the family owner can change the capacity.',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ]),
      ),
    );
  }
}