import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_info.dart';
import '../../providers/auth_provider.dart';
import '../trusted/trusted_widgets.dart';
import 'contact_actions.dart';
import 'legal_content.dart';
import 'legal_screen.dart';

class DataDeletionScreen extends StatelessWidget {
  const DataDeletionScreen({super.key});

  Future<void> _request(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Request account deletion?'),
        content: const Text(
          'This opens your email app with a ready-made deletion request. '
          'Your account is not deleted until we verify and process the request. '
          'Deleted data cannot be recovered.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final user = context.read<AuthProvider>().user;
    await composeEmail(
      context,
      to: AppInfo.privacy,
      subject: '${AppInfo.appName} - Account deletion request',
      body: 'Please delete my ${AppInfo.appName} account and personal data.\n\n'
          'Account email: ${user?.email ?? ''}\n'
          'Name: ${user?.name ?? ''}\n\n'
          'I understand this cannot be undone.\n',
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Data Deletion Policy')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              color: trustedCard(context),
              child: ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text('Data Deletion Policy', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                subtitle: Text('Last updated: ${AppInfo.policyUpdated}'),
              ),
            ),
            const DraftNotice(),
            for (final s in deletionSections) LegalSectionView(s),
            const SizedBox(height: 24),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
              onPressed: () => _request(context),
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Request Account Deletion'),
            ),
            const SizedBox(height: 8),
            Text(
              AppInfo.privacy.isEmpty ? 'The privacy contact email is not set up yet.' : 'Request goes to ${AppInfo.privacy}',
              textAlign: TextAlign.center,
              style: tt.bodySmall,
            ),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }
}