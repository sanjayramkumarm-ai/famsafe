import 'package:flutter/material.dart';
import '../../core/app_info.dart';
import '../trusted/trusted_widgets.dart';
import 'contact_actions.dart';
import 'legal_content.dart';

class LegalSectionView extends StatelessWidget {
  const LegalSectionView(this.section, {super.key});
  final LegalSection section;
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(section.heading, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        for (final p in section.paragraphs)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(p, style: tt.bodyMedium?.copyWith(height: 1.45))),
        for (final b in section.bullets)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 2, right: 8), child: Text('\u2022')),
              Expanded(child: Text(b, style: tt.bodyMedium?.copyWith(height: 1.45))),
            ]),
          ),
      ]),
    );
  }
}

class DraftNotice extends StatelessWidget {
  const DraftNotice({super.key});
  @override
  Widget build(BuildContext context) {
    if (!AppInfo.showDraftNotice) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        color: trustedCard(context),
        child: const ListTile(
          leading: Icon(Icons.edit_note_outlined),
          title: Text('Draft wording'),
          subtitle: Text('This text is written in plain language and is waiting for review before the public release.'),
        ),
      ),
    );
  }
}

class ContactFooter extends StatelessWidget {
  const ContactFooter({super.key, required this.email, required this.subject});
  final String email;
  final String subject;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Card(
        color: trustedCard(context),
        child: ListTile(
          leading: const Icon(Icons.mail_outline),
          title: const Text('Questions?'),
          subtitle: Text(email.isEmpty ? 'Contact email not set up yet.' : email),
          trailing: email.isEmpty ? null : const Icon(Icons.chevron_right),
          onTap: email.isEmpty ? null : () => composeEmail(context, to: email, subject: subject, body: ''),
        ),
      ),
    );
  }
}

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.title, required this.icon, required this.sections});
  final String title;
  final IconData icon;
  final List<LegalSection> sections;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              color: trustedCard(context),
              child: ListTile(
                leading: Icon(icon),
                title: Text(title, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                subtitle: Text('Last updated: ${AppInfo.policyUpdated}'),
              ),
            ),
            const DraftNotice(),
            for (final s in sections) LegalSectionView(s),
            ContactFooter(email: AppInfo.privacy, subject: '${AppInfo.appName} - $title question'),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }
}