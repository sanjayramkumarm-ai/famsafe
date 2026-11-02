import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/app_info.dart';
import '../trusted/trusted_widgets.dart';
import 'contact_actions.dart';

class ShareScreen extends StatelessWidget {
  const ShareScreen({super.key});

  Future<void> _share(BuildContext context) async {
    try {
      await Share.share(AppInfo.shareText, subject: 'Try ${AppInfo.appName}');
    } catch (_) {
      if (context.mounted) showSnack(context, 'Could not open the share menu.');
    }
  }

  Future<void> _copy(BuildContext context) async {
    final hasLink = AppInfo.shareLink.isNotEmpty;
    await Clipboard.setData(ClipboardData(text: hasLink ? AppInfo.shareLink : AppInfo.shareText));
    if (context.mounted) showSnack(context, hasLink ? 'Link copied' : 'Message copied');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Share FamSafe')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Center(
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(shape: BoxShape.circle, color: cs.primary.withAlpha(36)),
                child: Icon(Icons.share_outlined, size: 48, color: cs.primary),
              ),
            ),
            const SizedBox(height: 20),
            Text('Invite people to FamSafe',
                textAlign: TextAlign.center, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Send the app to friends and family so you can stay connected.',
                textAlign: TextAlign.center, style: tt.bodyMedium),
            const SizedBox(height: 20),
            Card(
              color: trustedCard(context),
              child: Padding(padding: const EdgeInsets.all(16), child: Text(AppInfo.shareText, style: tt.bodyMedium)),
            ),
            if (AppInfo.shareLink.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('The download link is not set up yet, so only the message will be shared.',
                    textAlign: TextAlign.center, style: tt.bodySmall),
              ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => _share(context),
              icon: const Icon(Icons.share_outlined),
              label: const Text('Share FamSafe'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _copy(context),
              icon: const Icon(Icons.copy_rounded),
              label: Text(AppInfo.shareLink.isEmpty ? 'Copy message' : 'Copy link'),
            ),
          ]),
        ),
      ),
    );
  }
}