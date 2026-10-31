import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

class InviteCodeCard extends StatelessWidget {
  const InviteCodeCard({super.key, required this.code, this.expiresAt, this.maxUses});
  final String code;
  final DateTime? expiresAt;
  final int? maxUses;

  static String pretty(String c) =>
      c.length == 10 ? '${c.substring(0, 5)}-${c.substring(5)}' : c;

  String _expiryText() {
    if (expiresAt == null) return '';
    return 'Expires ${DateFormat('d MMM, h:mm a').format(expiresAt!.toLocal())}';
  }

  String _message() {
    final b = StringBuffer('Join my family on FamSafe!\nInvitation code: ${pretty(code)}');
    final e = _expiryText();
    if (e.isNotEmpty) b.write('\n$e');
    return b.toString();
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: pretty(code)));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invitation code copied'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _share(BuildContext context) async {
    try {
      await Share.share(_message(), subject: 'Join my family on FamSafe');
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sharing is not available here. Use Copy instead.'), behavior: SnackBarBehavior.floating),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final details = [
      if (_expiryText().isNotEmpty) _expiryText(),
      if (maxUses != null) 'Up to $maxUses ${maxUses == 1 ? 'use' : 'uses'}',
    ].join(' · ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text('Invitation code', style: tt.labelLarge),
            const SizedBox(height: 8),
            SelectableText(
              pretty(code),
              textAlign: TextAlign.center,
              style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 3, color: cs.primary),
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(details, textAlign: TextAlign.center, style: tt.bodySmall),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => _copy(context),
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _share(context),
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Share'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showInviteCodeDialog(BuildContext context, String code, {DateTime? expiresAt, int? maxUses}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InviteCodeCard(code: code, expiresAt: expiresAt, maxUses: maxUses),
              const SizedBox(height: 8),
              Text(
                'This code is shown only once. Copy or share it now.',
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
            ],
          ),
        ),
      ),
    ),
  );
}